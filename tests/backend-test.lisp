(in-package #:doc-extract-backend-libreoffice/tests)

(deftest conversion-target-text-first
  (ok (eq :html (conversion-target :rtf)))
  (ok (eq :html (conversion-target :txt)))
  (ok (eq :html (conversion-target :csv)))
  (ok (eq :pdf (conversion-target :docx)))
  (ok (eq :pdf (conversion-target :odt)))
  (ok (eq :pdf (conversion-target :pptx))))

(deftest infer-office-format-from-pathname
  (ok (eq :rtf (infer-office-format (sample-rtf-path) nil)))
  (ok (eq :docx (infer-office-format (sample-docx-path) nil)))
  (ok (eq :odt (infer-office-format #p"/tmp/memo.odt" nil)))
  (ok (eq :docx (infer-office-format "not-a-path" nil))))

(deftest sandbox-spec-isolation
  (uiop:with-temporary-file (:pathname input :keep t :type "docx")
    (with-open-file (s input :direction :output :if-exists :supersede)
      (write-string "x" s))
    (let* ((out (uiop:ensure-directory-pathname
                 (merge-pathnames "lo-spec/" (uiop:temporary-directory))))
           (backend (make-libreoffice-backend
                     :image "docker.io/linuxserver/libreoffice:latest"
                     :wall-clock 120))
           (spec (make-conversion-spec backend input out :format :docx)))
      (ok (compute-protocol:sandbox-spec-p spec))
      (ok (eq :none (compute-protocol:sandbox-spec-network spec)))
      (ok (= 120 (compute-protocol:sandbox-spec-wall-clock spec)))
      (ok (string= "docker.io/linuxserver/libreoffice:latest"
                   (compute-protocol:sandbox-spec-runtime spec)))
      (let ((cmd (compute-protocol:sandbox-spec-command spec)))
        (ok (equal "--headless" (second cmd)))
        (ok (find "--convert-to" cmd :test #'string=))
        (ok (find "pdf" cmd :test #'string=)))
      (ok (plusp (length (compute-protocol:sandbox-spec-mounts spec)))))))

(deftest register-priority-below-docling
  (ok (= 50 +docling-priority+))
  (ok (= 40 +unstructured-priority+))
  (ok (= 20 +libreoffice-priority+))
  (ok (> +docling-priority+ +libreoffice-priority+))
  (ok (> +unstructured-priority+ +libreoffice-priority+))
  (ok (> +libreoffice-priority+ 10))
  (let ((doc-extract-protocol:*extractors* nil)
        (lo (make-libreoffice-backend))
        (docling (make-instance 'doc-extract-protocol:doc-extract-backend)))
    (register-libreoffice-extractor :backend lo)
    (doc-extract-protocol:register-extractor docling
                                             :formats '(:docx)
                                             :priority +docling-priority+)
    (ok (eq docling (doc-extract-protocol:find-extractor :docx)))))

(deftest mock-soffice-extract-document
  (chmod-stub)
  (let* ((delegate (make-instance 'mock-extractor))
         (compute (compute-protocol:make-native-process-backend))
         (backend (make-libreoffice-backend
                   :compute-backend compute
                   :delegate delegate
                   :soffice (uiop:native-namestring (stub-soffice-path))))
         (doc (doc-extract-protocol:extract-document
               backend (sample-docx-path) :format :docx)))
    (ok (doc-extract-protocol:extracted-document-p doc))
    (ok (equal "Canned"
               (doc-extract-protocol:document-metadata-title
                (doc-extract-protocol:extracted-document-metadata doc))))
    (ok (find :document (mock-seen delegate) :key #'first))
    (let ((seen (find :document (mock-seen delegate) :key #'first)))
      (ok (eq :pdf (third seen)))
      (ok (equal "pdf" (pathname-type (second seen)))))))

(deftest mock-soffice-extract-sections-html-target
  (chmod-stub)
  (let* ((delegate (make-instance 'mock-extractor))
         (backend (make-libreoffice-backend
                   :compute-backend (compute-protocol:make-native-process-backend)
                   :delegate delegate
                   :soffice (uiop:native-namestring (stub-soffice-path))))
         (sections (doc-extract-protocol:extract-sections
                    backend (sample-rtf-path) :format :rtf)))
    (ok (consp sections))
    (ok (doc-extract-protocol:extracted-section-p (first sections)))
    (let ((seen (find :sections (mock-seen delegate) :key #'first)))
      (ok seen)
      (ok (eq :html (third seen)))
      (ok (equal "html" (pathname-type (second seen)))))))

(deftest recording-compute-writes-and-delegates
  (let* ((delegate (make-instance 'mock-extractor))
         (compute (make-instance 'recording-compute))
         (backend (make-libreoffice-backend
                   :compute-backend compute
                   :delegate delegate
                   :image "example/soffice:test"))
         (doc (doc-extract-protocol:extract-document
               backend (sample-docx-path) :format :odt)))
    (ok (doc-extract-protocol:extracted-document-p doc))
    (let ((spec (recording-last-spec compute)))
      (ok spec)
      (ok (eq :none (compute-protocol:sandbox-spec-network spec)))
      (ok (= 120 (compute-protocol:sandbox-spec-wall-clock spec)))
      (ok (string= "example/soffice:test"
                   (compute-protocol:sandbox-spec-runtime spec))))))

(deftest live-soffice-gated
  (if (not (live-enabled-p))
      (skip "set COMPUTE_* or DOC_EXTRACT_LIBREOFFICE_LIVE and install soffice")
      (let* ((delegate (make-instance 'mock-extractor))
             (backend (make-libreoffice-backend
                       :compute-backend (compute-protocol:make-native-process-backend)
                       :delegate delegate
                       :soffice (live-soffice)))
             (doc (doc-extract-protocol:extract-document
                   backend (sample-rtf-path) :format :rtf)))
        (ok (doc-extract-protocol:extracted-document-p doc))
        (ok (find :document (mock-seen delegate) :key #'first)))))
