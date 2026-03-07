;;; syllabify.el --- syllable count overlays  -*- lexical-binding: t; -*-

(defgroup syllabify nil
  "display syllable counts per line."
  :group 'tools)

(defcustom syllabify-modes '(markdown-mode text-mode)
  "major modes where syllabify-mode auto-enables."
  :type '(repeat symbol)
  :group 'syllabify)

(defcustom syllabify-debounce 0.3
  "idle seconds before recounting after a change."
  :type 'number
  :group 'syllabify)

(defcustom syllabify-face 'shadow
  "face for syllable count overlays."
  :type 'face
  :group 'syllabify)

(defvar syllabify--dir
  (file-name-directory (or load-file-name buffer-file-name))
  "directory containing this file, used to find serve.py.")

(defvar syllabify--proc nil)
(defvar syllabify--lbuf "")
(defvar syllabify--pending-buf nil)
(defvar syllabify--pending-counts nil)

(defvar-local syllabify--timer nil)


(defun syllabify--apply (buf counts)
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (setq left-margin-width 3)
      (dolist (win (get-buffer-window-list buf nil t))
        (set-window-margins win 3 (cdr (window-margins win))))
      (remove-overlays (point-min) (point-max) 'syllabify t)
      (save-excursion
        (goto-char (point-min))
        (dolist (n counts)
          (when (> n 0)
            (let ((ov (make-overlay (point) (point))))
              (overlay-put ov 'syllabify t)
              (overlay-put ov 'before-string
                           (propertize " "
                                       'display
                                       `((margin left-margin)
                                         ,(propertize (format "%2d" n)
                                                      'face syllabify-face))))))
          (unless (eobp)
            (forward-line 1)))))))

(defun syllabify--process-line (line)
  (cond
   ((string= line "ready") nil)
   ((string= line "<<<END>>>")
    (when (and syllabify--pending-buf syllabify--pending-counts)
      (syllabify--apply syllabify--pending-buf
                        (nreverse syllabify--pending-counts)))
    (setq syllabify--pending-buf    nil
          syllabify--pending-counts nil))
   ((not (string-empty-p line))
    (push (string-to-number line) syllabify--pending-counts))))

(defun syllabify--filter (_proc string)
  (setq syllabify--lbuf (concat syllabify--lbuf string))
  (let ((lines (split-string syllabify--lbuf "\n")))
    (setq syllabify--lbuf (car (last lines)))
    (mapc #'syllabify--process-line (butlast lines))))

(defun syllabify--ensure-proc ()
  (unless (and syllabify--proc (process-live-p syllabify--proc))
    (let* ((root  (expand-file-name ".." syllabify--dir))
           (serve (expand-file-name "serve.py" root))
           (default-directory root))
      (setq syllabify--lbuf ""
            syllabify--pending-buf    nil
            syllabify--pending-counts nil)
      (setq syllabify--proc
            (make-process
             :name    "syllabify"
             :buffer  nil
             :command (list "uv" "run" "python" serve)
             :filter  #'syllabify--filter
             :stderr  (get-buffer-create "*syllabify-stderr*")
             :noquery t)))))

(defun syllabify--send (buf)
  (syllabify--ensure-proc)
  (when (buffer-live-p buf)
    (setq syllabify--pending-buf    buf
          syllabify--pending-counts nil)
    (with-current-buffer buf
      (let* ((text  (buffer-substring-no-properties (point-min) (point-max)))
             (lines (split-string text "\n")))
        (when (string-empty-p (car (last lines)))
          (setq lines (butlast lines)))
        (process-send-string
         syllabify--proc
         (concat (mapconcat #'identity lines "\n") "\n<<<END>>>\n"))))))

(defun syllabify--schedule (&rest _)
  (when syllabify-mode
    (when syllabify--timer
      (cancel-timer syllabify--timer))
    (setq-local syllabify--timer
                (run-at-time syllabify-debounce nil
                             #'syllabify--send (current-buffer)))))

(defun syllabify--enable ()
  (syllabify--ensure-proc)
  (add-hook 'after-change-functions #'syllabify--schedule nil t)
  (syllabify--schedule))

(defun syllabify--disable ()
  (remove-hook 'after-change-functions #'syllabify--schedule t)
  (when syllabify--timer
    (cancel-timer syllabify--timer)
    (setq-local syllabify--timer nil))
  (remove-overlays (point-min) (point-max) 'syllabify t)
  (setq left-margin-width 0)
  (dolist (win (get-buffer-window-list (current-buffer) nil t))
    (set-window-margins win 0 (cdr (window-margins win)))))

;;;###autoload
(define-minor-mode syllabify-mode
  "show syllable counts in the left margin."
  :lighter " syl"
  (if syllabify-mode
      (syllabify--enable)
    (syllabify--disable)))

;;;###autoload
(defun syllabify--maybe-enable ()
  (when (memq major-mode syllabify-modes)
    (syllabify-mode 1)))

;;;###autoload
(define-globalized-minor-mode global-syllabify-mode
  syllabify-mode
  syllabify--maybe-enable)

(provide 'syllabify)
;;; syllabify.el ends here
