(in-package #:doc-extract-backend-libreoffice/tests)

(defun fixtures-dir ()
  (asdf:system-relative-pathname "doc-extract-backend-libreoffice"
                                 "tests/fixtures/"))

(defun stub-soffice-path ()
  (asdf:system-relative-pathname "doc-extract-backend-libreoffice"
                                 "tests/fixtures/soffice"))

(defun stub-soffice-cmd-path ()
  (asdf:system-relative-pathname "doc-extract-backend-libreoffice"
                                 "tests/fixtures/soffice.cmd"))

(defun stub-soffice-argv ()
  "Native-process argv head for the platform stub. Windows cannot exec a shebang
   script; CreateProcess also will not run a .cmd as an image — use cmd /c."
  (if (uiop:os-windows-p)
      (list "cmd" "/c" (uiop:native-namestring (stub-soffice-cmd-path)))
      (list (uiop:native-namestring (stub-soffice-path)))))

(defun sample-rtf-path ()
  (asdf:system-relative-pathname "doc-extract-backend-libreoffice"
                                 "tests/fixtures/sample.rtf"))

(defun sample-docx-path ()
  (asdf:system-relative-pathname "doc-extract-backend-libreoffice"
                                 "tests/fixtures/sample.docx"))

(defun canned-document ()
  (doc-extract-protocol:ensure-ids
   (doc-extract-protocol:make-extracted-document
    :metadata (doc-extract-protocol:make-document-metadata
               :title "Canned" :mimetype "application/pdf")
    :blocks (list (doc-extract-protocol:make-section-block
                   :title "Canned"
                   :level 1
                   :children (list (doc-extract-protocol:make-text-block
                                    :text "hello from mock extractor")))))))

(defun canned-sections ()
  (list (doc-extract-protocol:make-extracted-section
         :title "Canned" :text "hello from mock extractor" :level 1)))

(defclass mock-extractor (doc-extract-protocol:doc-extract-backend)
  ((document :initarg :document :accessor mock-document
             :initform (canned-document))
   (sections :initarg :sections :accessor mock-sections
             :initform (canned-sections))
   (text :initarg :text :accessor mock-text
         :initform "hello from mock extractor")
   (metadata :initarg :metadata :accessor mock-metadata
             :initform '(:title "Canned" :format :pdf))
   (seen :initform nil :accessor mock-seen)))

(defmethod doc-extract-protocol:extract-document
    ((backend mock-extractor) source &key format)
  (push (list :document source format) (mock-seen backend))
  (mock-document backend))

(defmethod doc-extract-protocol:extract-sections
    ((backend mock-extractor) source &key format)
  (push (list :sections source format) (mock-seen backend))
  (mock-sections backend))

(defmethod doc-extract-protocol:extract-text
    ((backend mock-extractor) source &key format)
  (push (list :text source format) (mock-seen backend))
  (mock-text backend))

(defmethod doc-extract-protocol:extract-metadata
    ((backend mock-extractor) source &key format)
  (push (list :metadata source format) (mock-seen backend))
  (mock-metadata backend))

(defclass failing-compute (compute-protocol:compute-backend)
  ((stderr :initarg :stderr :accessor failing-compute-stderr
           :initform "soffice: ConvertTo failed")))

(defmethod compute-protocol:run-sandboxed ((backend failing-compute) spec)
  (declare (ignore spec))
  (compute-protocol:make-sandbox-result
   :exit-code 1
   :stdout ""
   :stderr (failing-compute-stderr backend)))

(defclass recording-compute (compute-protocol:compute-backend)
  ((last-spec :initform nil :accessor recording-last-spec)
   (write-output-p :initarg :write-output-p :initform t
                   :accessor recording-write-output-p)))

(defmethod compute-protocol:run-sandboxed ((backend recording-compute) spec)
  (let ((spec (compute-protocol:coerce-sandbox-spec spec)))
    (setf (recording-last-spec backend) spec)
    (when (recording-write-output-p backend)
      (let* ((cmd (compute-protocol:sandbox-spec-command spec))
             (convert (position "--convert-to" cmd :test #'string=))
             (outdir (position "--outdir" cmd :test #'string=))
             (ext (and convert (nth (1+ convert) cmd)))
             (dir (and outdir (nth (1+ outdir) cmd)))
             (input (car (last cmd))))
        (when (and ext dir input)
          (let ((out (make-pathname :name (pathname-name input)
                                    :type ext
                                    :defaults (uiop:ensure-directory-pathname dir))))
            (ensure-directories-exist out)
            (with-open-file (s out :direction :output :if-exists :supersede
                                   :if-does-not-exist :create)
              (write-string "tiny-converted" s))))))
    (compute-protocol:make-sandbox-result :exit-code 0 :stdout "" :stderr "")))

(defun %env (name)
  (let ((v (uiop:getenv name)))
    (and v (plusp (length v)) v)))

(defun command-available-p (name)
  (handler-case
      (zerop (nth-value 2 (uiop:run-program (list name "--version")
                                            :ignore-error-status t
                                            :output :string
                                            :error-output :string)))
    (error () nil)))

(defun live-enabled-p ()
  "Live convert is gated on COMPUTE_* / DOC_EXTRACT_LIBREOFFICE_LIVE
   plus a host soffice (podman image convert is not a default-CI dep)."
  (and (or (%env "COMPUTE_BACKEND")
           (%env "COMPUTE_IMAGE")
           (%env "COMPUTE_PODMAN")
           (%env "DOC_EXTRACT_LIBREOFFICE_LIVE"))
       (or (command-available-p "soffice")
           (command-available-p "libreoffice"))))

(defun live-soffice ()
  (cond
    ((command-available-p "soffice") "soffice")
    ((command-available-p "libreoffice") "libreoffice")
    (t nil)))

(defun chmod-stub ()
  (unless (uiop:os-windows-p)
    (let ((path (stub-soffice-path)))
      (when (probe-file path)
        (handler-case
            (uiop:run-program (list "chmod" "+x" (uiop:native-namestring path))
                              :ignore-error-status t)
          (error ())))))
  (stub-soffice-argv))
