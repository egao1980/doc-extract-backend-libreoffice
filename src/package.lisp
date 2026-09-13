(defpackage #:doc-extract-backend-libreoffice
  (:use #:cl #:doc-extract-protocol #:compute-protocol)
  (:nicknames #:stack-doc-extract-lo)
  (:export #:+docling-priority+
           #:+unstructured-priority+
           #:+libreoffice-priority+
           #:+default-wall-clock+
           #:+default-soffice-image+
           #:+office-formats+
           #:+text-first-formats+

           #:conversion-failed
           #:conversion-failed-stderr
           #:conversion-failed-source
           #:conversion-failed-format
           #:use-alternate-backend

           #:libreoffice-backend
           #:make-libreoffice-backend
           #:use-libreoffice-backend
           #:libreoffice-compute-backend
           #:libreoffice-delegate-registry
           #:libreoffice-delegate
           #:libreoffice-image
           #:libreoffice-soffice
           #:libreoffice-wall-clock

           #:conversion-target
           #:make-conversion-spec
           #:infer-office-format
           #:register-libreoffice-extractor))

(in-package #:doc-extract-backend-libreoffice)
