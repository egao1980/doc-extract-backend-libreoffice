(in-package #:doc-extract-backend-libreoffice)

(define-condition conversion-failed (doc-extract-error)
  ((stderr :initarg :stderr :reader conversion-failed-stderr :initform "")
   (source :initarg :source :reader conversion-failed-source :initform nil))
  (:report (lambda (c s)
             (format s "LibreOffice conversion failed~@[ for ~s~]~@[: ~a~]"
                     (or (conversion-failed-source c)
                         (doc-extract-error-format c))
                     (or (doc-extract-error-message c)
                         (let ((err (conversion-failed-stderr c)))
                           (and err (plusp (length err)) err)))))))

(defun conversion-failed-format (condition)
  "Format keyword associated with CONDITION (inherited slot)."
  (doc-extract-error-format condition))
