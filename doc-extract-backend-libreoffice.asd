(defsystem "doc-extract-backend-libreoffice"
  :version "0.1.0"
  :description "LibreOffice convert-then-delegate backend for doc-extract-protocol (A9 sandbox)"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ("doc-extract-protocol" "compute-protocol")
  :serial t
  :pathname "src"
  :components ((:file "package")
               (:file "conditions")
               (:file "backend"))
  :in-order-to ((test-op (test-op "doc-extract-backend-libreoffice/tests"))))

(defsystem "doc-extract-backend-libreoffice/tests"
  :depends-on ("doc-extract-backend-libreoffice" (:version "rove" "0.15.1") (:version "rove-fixtures" "0.1.2"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "helpers")
               (:file "backend-test")
               (:file "restarts-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "tests failed for ~A" (component-name c)))))
