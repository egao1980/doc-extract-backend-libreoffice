(in-package #:doc-extract-backend-libreoffice)

;;; Registry priorities (higher wins in FIND-EXTRACTOR).
;;; Documented here so profile factories can override without a new mechanism.
;;;
;;;   docling        50   — richest layout (doc-extract-backend-docling)
;;;   unstructured   40   — HTTP element stream (doc-extract-backend-unstructured)
;;;   libreoffice    20   — this backend (convert-then-delegate)
;;;   colocated      10   — doc-extract-protocol HTML / DOCX-zip defaults
(defconstant +docling-priority+ 50)
(defconstant +unstructured-priority+ 40)
(defconstant +libreoffice-priority+ 20)
(defconstant +default-wall-clock+ 120)

(defparameter +default-soffice-image+
  "docker.io/linuxserver/libreoffice:latest"
  "Container image that provides `soffice` for A9 sandbox runs.")

(defparameter +office-formats+
  '(:doc :docx :dot :dotx :odt :ott :rtf :sxw :wpd
    :ppt :pptx :odp :otp :sxi
    :xls :xlsx :ods :ots :sxc
    :csv :txt :text :fodt :fodp :fods)
  "Office / StarOffice formats this backend self-registers for.")

(defparameter +text-first-formats+
  '(:rtf :txt :text :csv :html :htm :fodt :fodp :fods)
  "Formats converted with `--convert-to html` instead of `pdf`.")

(defclass libreoffice-backend (doc-extract-backend)
  ((compute-backend :initarg :compute-backend
                    :accessor libreoffice-compute-backend
                    :initform nil
                    :documentation "A9 compute-protocol backend (podman in production).")
   (delegate-registry :initarg :delegate-registry
                      :accessor libreoffice-delegate-registry
                      :initform nil
                      :documentation "Extractor registry list used after conversion.")
   (delegate :initarg :delegate
             :accessor libreoffice-delegate
             :initform nil
             :documentation "Optional extractor instance; wins over FIND-EXTRACTOR.")
   (image :initarg :image
          :accessor libreoffice-image
          :initform +default-soffice-image+)
   (soffice :initarg :soffice
            :accessor libreoffice-soffice
            :initform "soffice"
            :documentation "soffice argv head: a string, or a list (e.g. cmd /c stub.cmd).")
   (wall-clock :initarg :wall-clock
               :accessor libreoffice-wall-clock
               :initform +default-wall-clock+)))

(defun make-libreoffice-backend (&rest args
                                 &key compute-backend delegate-registry
                                   delegate image soffice wall-clock)
  (declare (ignore compute-backend delegate-registry delegate image soffice
                   wall-clock))
  (apply #'make-instance 'libreoffice-backend args))

(defun use-libreoffice-backend (&rest args)
  (setf *doc-extract-backend* (apply #'make-libreoffice-backend args)))

(defun register-libreoffice-extractor
    (&key (backend 'libreoffice-backend)
       (formats +office-formats+)
       (priority +libreoffice-priority+))
  (register-extractor backend :formats formats :priority priority))

(defun infer-office-format (source format)
  (or (canonicalize-format format)
      (canonicalize-format
       (typecase source
         (pathname source)
         (string (if (or (find #\Newline source)
                         (not (find #\. source :from-end t)))
                     nil
                     source))
         (t nil)))
      :docx))

(defun conversion-target (format)
  "Keyword `:pdf` or `:html` for FORMAT."
  (let ((fmt (canonicalize-format format)))
    (if (member fmt +text-first-formats+ :test #'eq)
        :html
        :pdf)))

(defun %namestring (path)
  (uiop:native-namestring path))

(defun %input-basename (path)
  (or (pathname-name path) "input"))

(defun %target-extension (target)
  (ecase target
    (:pdf "pdf")
    (:html "html")))

(defun converted-output-path (out-dir input-path target)
  (make-pathname :name (%input-basename input-path)
                 :type (%target-extension target)
                 :defaults (uiop:ensure-directory-pathname out-dir)))

(defun %soffice-argv (backend)
  "Command prefix for soffice. A list is used as-is (Windows: cmd /c stub.cmd)."
  (let ((s (libreoffice-soffice backend)))
    (etypecase s
      (string (list s))
      (pathname (list (%namestring s)))
      (cons (mapcar (lambda (x)
                      (etypecase x
                        (string x)
                        (pathname (%namestring x))))
                    s)))))

(defun make-conversion-spec (backend input-path out-dir &key format)
  "Build the A9 SANDBOX-SPEC for a soffice convert of INPUT-PATH."
  (check-type backend libreoffice-backend)
  (let* ((fmt (infer-office-format input-path format))
         (target (conversion-target fmt))
         (ext (%target-extension target))
         (in-dir (uiop:pathname-directory-pathname
                  (uiop:ensure-absolute-pathname
                   input-path *default-pathname-defaults*)))
         (out (uiop:ensure-directory-pathname out-dir)))
    (make-sandbox-spec
     :command (append (%soffice-argv backend)
                      (list "--headless"
                            "--convert-to" ext
                            "--outdir" (%namestring out)
                            (%namestring input-path)))
     :runtime (libreoffice-image backend)
     :mounts (list (list in-dir in-dir)
                   (list out out))
     :network :none
     :wall-clock (or (libreoffice-wall-clock backend) +default-wall-clock+))))

(defun %ensure-compute (backend)
  (or (libreoffice-compute-backend backend)
      *compute-backend*
      (make-native-process-backend)))

(defun %write-source-file (source format)
  "Return (values pathname ephemeral-p). Ephemeral files must be deleted."
  (let* ((fmt (infer-office-format source format))
         (ext (string-downcase (symbol-name fmt))))
    (etypecase source
      (pathname
       (values (uiop:ensure-absolute-pathname source *default-pathname-defaults*)
               nil))
      (string
       (let ((path (uiop:with-temporary-file (:pathname p :keep t :type ext)
                     p)))
         (with-open-file (s path :direction :output :if-exists :supersede
                                 :if-does-not-exist :create)
           (write-string source s))
         (values path t)))
      ((vector (unsigned-byte 8))
       (let ((path (uiop:with-temporary-file (:pathname p :keep t :type ext)
                     p)))
         (with-open-file (s path :direction :output :if-exists :supersede
                                 :if-does-not-exist :create
                                 :element-type '(unsigned-byte 8))
           (write-sequence source s))
         (values path t))))))

(defun %make-temp-dir ()
  (let* ((base (uiop:temporary-directory))
         (name (format nil "lo-out-~a-~a/"
                       (get-universal-time)
                       (random 1000000000)))
         (dir (uiop:ensure-directory-pathname (merge-pathnames name base))))
    (ensure-directories-exist dir)
    dir))

(defun %stderr-of (result)
  (if (and result (sandbox-result-p result))
      (or (sandbox-result-stderr result) "")
      ""))

(defun %successful-result-p (result)
  (and result
       (sandbox-result-p result)
       (let ((code (sandbox-result-exit-code result)))
         (and (integerp code) (zerop code)))))

(defun %signal-conversion-failed (source format result &optional extra)
  (error 'conversion-failed
         :source source
         :format format
         :stderr (let ((err (%stderr-of result)))
                   (if (and extra (plusp (length extra)))
                       (if (plusp (length err))
                           (format nil "~a~%~a" err extra)
                           extra)
                       err))
         :message extra))

(defun convert-into (backend input-path out-dir &key format source)
  "Run soffice in the A9 sandbox. Return the converted pathname.
   Signals CONVERSION-FAILED with USE-ALTERNATE-BACKEND."
  (let* ((fmt (infer-office-format input-path format))
         (target (conversion-target fmt))
         (spec (make-conversion-spec backend input-path out-dir :format fmt))
         (compute (%ensure-compute backend))
         (result (run-sandboxed compute spec))
         (out (converted-output-path out-dir input-path target)))
    (cond
      ((not (%successful-result-p result))
       (%signal-conversion-failed (or source input-path) fmt result
                                  "soffice exited non-zero"))
      ((not (probe-file out))
       (%signal-conversion-failed (or source input-path) fmt result
                                  (format nil "converted file missing: ~a" out)))
      (t out))))

(defun %delegate-for (backend converted-path target)
  (declare (ignore converted-path))
  (or (libreoffice-delegate backend)
      (let ((*extractors* (or (libreoffice-delegate-registry backend)
                              *extractors*)))
        (find-extractor target :registry *extractors*))))

(defun %invoke-delegate (operation delegate converted target)
  (ecase operation
    (:document (extract-document delegate converted :format target))
    (:sections (extract-sections delegate converted :format target))
    (:text (extract-text delegate converted :format target))
    (:metadata (extract-metadata delegate converted :format target))))

(defun %invoke-alternate (operation alternate source format)
  (ecase operation
    (:document (extract-document alternate source :format format))
    (:sections (extract-sections alternate source :format format))
    (:text (extract-text alternate source :format format))
    (:metadata (extract-metadata alternate source :format format))))

(defun call-with-converted (backend source format operation)
  (let ((fmt (infer-office-format source format)))
    (restart-case
        (multiple-value-bind (input ephemeral-p)
            (%write-source-file source fmt)
          (let ((out-dir (%make-temp-dir)))
            (unwind-protect
                 (let* ((converted (convert-into backend input out-dir
                                                 :format fmt :source source))
                        (target (conversion-target fmt))
                        (delegate (%delegate-for backend converted target)))
                   (%invoke-delegate operation delegate converted target))
              (when ephemeral-p
                (ignore-errors (delete-file input)))
              (ignore-errors
               (uiop:delete-directory-tree out-dir
                                           :validate t
                                           :if-does-not-exist :ignore)))))
      (use-alternate-backend (alternate)
        :report "Use an alternate extractor on the original source"
        :interactive (lambda ()
                       (format *query-io* "Alternate backend: ")
                       (force-output *query-io*)
                       (list (read *query-io*)))
        (%invoke-alternate operation alternate source fmt)))))

(defmethod extract-document ((backend libreoffice-backend) source &key format)
  (call-with-converted backend source format :document))

(defmethod extract-sections ((backend libreoffice-backend) source &key format)
  (call-with-converted backend source format :sections))

(defmethod extract-text ((backend libreoffice-backend) source &key format)
  (call-with-converted backend source format :text))

(defmethod extract-metadata ((backend libreoffice-backend) source &key format)
  (call-with-converted backend source format :metadata))

(register-libreoffice-extractor)
