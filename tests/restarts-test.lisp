(in-package #:doc-extract-backend-libreoffice/tests)

(deftest conversion-failed-signals
  (let ((backend (make-libreoffice-backend
                  :compute-backend (make-instance 'failing-compute)
                  :delegate (make-instance 'mock-extractor))))
    (ok (signals (doc-extract-protocol:extract-document
                  backend (sample-docx-path) :format :docx)
                 'conversion-failed))))

(deftest conversion-failed-stderr-slot
  (let* ((backend (make-libreoffice-backend
                   :compute-backend (make-instance 'failing-compute
                                                   :stderr "boom-stderr")
                   :delegate (make-instance 'mock-extractor)))
         (caught nil))
    (handler-case
        (doc-extract-protocol:extract-document
         backend (sample-docx-path) :format :docx)
      (conversion-failed (c)
        (setf caught c)))
    (ok caught)
    (ok (search "boom-stderr" (conversion-failed-stderr caught)))))

(deftest use-alternate-backend-restart
  (let* ((alternate (make-instance 'mock-extractor
                                   :document (canned-document)))
         (backend (make-libreoffice-backend
                   :compute-backend (make-instance 'failing-compute)
                   :delegate (make-instance 'mock-extractor)))
         (got nil))
    (handler-bind ((conversion-failed
                    (lambda (c)
                      (declare (ignore c))
                      (invoke-restart 'use-alternate-backend alternate))))
      (setf got (doc-extract-protocol:extract-document
                 backend (sample-docx-path) :format :docx)))
    (ok (doc-extract-protocol:extracted-document-p got))
    (ok (equal "Canned"
               (doc-extract-protocol:document-metadata-title
                (doc-extract-protocol:extracted-document-metadata got))))
    (ok (find :document (mock-seen alternate) :key #'first))))

(deftest use-alternate-backend-for-sections
  (let* ((alternate (make-instance 'mock-extractor))
         (backend (make-libreoffice-backend
                   :compute-backend (make-instance 'failing-compute)
                   :delegate (make-instance 'mock-extractor)))
         (got nil))
    (handler-bind ((conversion-failed
                    (lambda (c)
                      (declare (ignore c))
                      (invoke-restart 'use-alternate-backend alternate))))
      (setf got (doc-extract-protocol:extract-sections
                 backend (sample-rtf-path) :format :rtf)))
    (ok (consp got))
    (ok (find :sections (mock-seen alternate) :key #'first))))
