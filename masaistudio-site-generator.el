;;; masaistudio-site-generator.el --- Non-destructive Sitemap-driven Static Site Generator for Emacs -*- lexical-binding: t; -*-

;; Copyright (C) 2026 chikuwatengu

;; Author: chikuwatengu
;; Version: 0.1.0-alpha
;; Package-Requires: ((emacs "28.1") (org "9.5"))
;; Keywords: outlines, wp, hypermedia, org, zola
;; URL: https://github.com

;;; Commentary:
;; 「原稿の部屋（Org-roam）を一切散らかさずに、ピカピカのWebサイトだけを錬成する！」
;;
;; masaistudio-site-generator.el は、たった1つの「構造化目次ファイル（サイトマップOrg）」を
;; マスターデータとして読み込み、散らばった Org-roam ノードや原稿ファイルを非破壊で集約し、
;; 高速静的サイトジェネレーター Zola 向けの Markdown / TOML フロントマター / Page Bundle 画像を
;; ワンコマンドで一括出力する Emacs パッケージです。
;;
;; 主な機能:
;; - 構造化目次ファイル（:EXPORT_FILE_NAME:）からの一括マルチページ生成
;; - 元原稿（Org-roamノード形式のメタデータ記述等）を一切汚さない非破壊ビルド（#+INCLUDE: ＆ 見出しセレクタ抽出 / Zola 向けの Markdown / TOML フロントマター / Page Bundle 画像アセットを一括生成するパッケージです）
;; - 相対パス #+SETUPFILE: / マクロの自動継承（my-ebook.el ルビ辞書との完全連携）
;; - Zola 標準 Page Bundle 方式による画像の自動同梱コピー
;; - [[id:UUID]] 内部リンクの自動URL解決（未公開ノードは平文フォールバックでリンク切れゼロ）
;; - ワンコマンドのローカルプレビューサーバー起動・停止（preview / preview-stop）
;; 将来的な org-publish バックエンドへの拡張を見据えた設計を備えています。

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'org)
(require 'org-element)
(require 'ox-md)

              ;;; ============================================================================
              ;;; 1. カスタマイズ変数（ユーザー設定項目）
              ;;; ============================================================================

(defgroup masaistudio-site-generator nil
  "構造化目次ファイルから静的サイトを一括生成するための設定群。"
  :group 'org-export
  :prefix "masaistudio-site-generator/")

(defcustom masaistudio-site-generator/backend 'zola
  "サイト生成のターゲットバックエンド（現在は `zola' に対応、将来 `org-publish' 等を拡張可能）。"
  :type '(choice (const :tag "Zola (Markdown + TOML frontmatter)" zola)
                 (const :tag "Org-publish (Experimental)" org-publish))
  :group 'masaistudio-site-generator)

(defcustom masaistudio-site-generator/site-root "~/repos/masaistudio/"
  "Zola サイトプロジェクトのルートディレクトリパス。"
  :type 'directory
  :group 'masaistudio-site-generator)

(defcustom masaistudio-site-generator/sitemap-file nil
  "構造化目次ファイル（CODE_MasaiStudio_公開コンテンツ管理.org）のパス。
              nil の場合は、現在開いているバッファを目次ファイルとして使用するか、対話的に選択します。"
  :type '(choice (const :tag "現在のバッファ / 対話選択" nil)
                 (file :tag "目次ファイルパス"))
  :group 'masaistudio-site-generator)

(defcustom masaistudio-site-generator/preview-port 1111
  "ローカルプレビューサーバー（zola serve）のポート番号。"
  :type 'integer
  :group 'masaistudio-site-generator)

              ;;; ============================================================================
              ;;; 2. プロパティ取得・パス解析ユーティリティ
              ;;; ============================================================================

(defun masaistudio-site-generator--get-prop (pom name)
  "見出し POM からハイフン/アンダースコアの揺れを吸収してプロパティ NAME を取得する。"
  (let* ((us (char-to-string 95))
         (h-name (replace-regexp-in-string us "-" name))
         (u-name (replace-regexp-in-string "-" us name)))
    (or (org-entry-get pom h-name nil)
        (org-entry-get pom u-name nil))))

(defun masaistudio-site-generator--parse-include-directive (text)
  "TEXT 内の最初の `#+INCLUDE:` 行を解析し、(:file 絶対パス :selector 見出し指定 :only-contents t/nil) を返す。"
  (with-temp-buffer
    (insert text)
    (goto-char (point-min))
    (let ((case-fold-search t))
      (when (re-search-forward "^[ \t]*#\\+INCLUDE:[ \t]+\"\\([^\"]+\\)\"\\(.*\\)$" nil t)
        (let* ((raw-target (match-string 1))
               (rest-args (match-string 2))
               (only-contents (string-match-p ":only-contents[ \t]+t" rest-args))
               (file-part raw-target)
               (selector nil))
          (when (string-match "^\\(.*?\\)::\\(.+\\)$" raw-target)
            (setq file-part (match-string 1 raw-target))
            (setq selector (match-string 2 raw-target)))
          (list :file (expand-file-name file-part)
                :selector selector
                :only-contents only-contents))))))

(defun masaistudio-site-generator--extract-source-bundle (inc-spec)
  "INC-SPEC に基づき、元原稿からヘッダ・本文・脚注・元ディレクトリを抽出する。"
  (let* ((orig-file (plist-get inc-spec :file))
         (selector (plist-get inc-spec :selector))
         (only-contents (plist-get inc-spec :only-contents))
         (orig-dir (file-name-directory orig-file)))
    (unless (file-exists-p orig-file)
      (user-error "INCLUDE 先のファイルが見つかりません: %s" orig-file))
    (with-temp-buffer
      (setq default-directory orig-dir)
      (insert-file-contents orig-file)
      (org-mode)
      (widen)
      ;; 1. org-collect-keywords で #+SETUPFILE: / #+MACRO: / #+LANGUAGE: を確実に収集し、絶対パスへ変換
      (let* ((kw-alist (org-collect-keywords '("SETUPFILE" "MACRO" "OPTIONS" "LANGUAGE" "PROPERTY")))
             (setup-files (cdr (assoc "SETUPFILE" kw-alist)))
             (preamble-lines nil))
        (dolist (sf setup-files)
          (push (format "#+SETUPFILE: %s" (expand-file-name (string-trim sf) orig-dir))
                preamble-lines))
        (dolist (kw '("MACRO" "OPTIONS" "LANGUAGE" "PROPERTY"))
          (dolist (val (cdr (assoc kw kw-alist)))
            (push (format "#+%s: %s" kw val) preamble-lines)))
        ;; 2. バッファ全体の脚注定義 [fn:...] を収集
        (let* ((ast (org-element-parse-buffer))
               (fn-defs nil)
               (_ (org-element-map ast 'footnote-definition
                    (lambda (fn)
                      (let ((beg (org-element-property :begin fn))
                            (end (org-element-property :end fn)))
                        (push (string-trim-right (buffer-substring-no-properties beg end)) fn-defs)))))
               (footnotes-str (mapconcat #'identity (nreverse fn-defs) "\n\n"))
               (first-heading (save-excursion
                                (goto-char (point-min))
                                (if (org-at-heading-p)
                                    (point)
                                  (if (outline-next-heading) (point) (point-max)))))
               (body-str ""))
          ;; 3. 見出しセレクタがあれば該当サブツリーへナローイング
          (goto-char (point-min))
          (if (and selector (string-prefix-p "*" selector))
              (let ((heading-title (string-trim (substring selector 1)))
                    (found nil))
                (while (and (not found) (outline-next-heading))
                  (when (string= (org-get-heading t t t t) heading-title)
                    (setq found t)
                    (org-narrow-to-subtree)
                    (when only-contents
                      (org-end-of-meta-data t)
                      (narrow-to-region (point) (point-max)))))
                (unless found
                  (user-error "指定された見出しが見つかりません: %s (%s)" heading-title orig-file)))
            (goto-char first-heading))
          (setq body-str (string-trim (buffer-substring-no-properties (point) (point-max))))
          (list :preamble (mapconcat #'identity (nreverse preamble-lines) "\n")
                :body body-str
                :footnotes footnotes-str
                :orig-dir orig-dir
                :orig-file orig-file))))))

            ;;; ============================================================================
            ;;; 3. IDリンク解決 ＆ Page Bundle 画像同梱処理
            ;;; ============================================================================
(defun masaistudio-site-generator--build-id-route-map (entries)
  "ENTRIES から、公開対象ファイルに紐づく Org-roam ID とサイトURLパスの対応表（alist）を作る。"
  (let ((route-map nil))
    (dolist (entry entries)
      (let* ((export-name (plist-get entry :export-file-name))
             (is-section (string-suffix-p "_index" export-name))
             (url-path (if is-section
                           (concat "/" (replace-regexp-in-string "_index\\'" "" export-name))
                         (concat "/" export-name "/")))
             (inc-spec (plist-get entry :include))
             (orig-file (and inc-spec (plist-get inc-spec :file))))
        (when (and orig-file (file-exists-p orig-file))
          (with-temp-buffer
            (insert-file-contents orig-file)
            (goto-char (point-min))
            (while (re-search-forward "^[ \t]*:ID:[ \t]*\\([^ \t\r\n]+\\)" nil t)
              (push (cons (match-string 1) url-path) route-map))))))
    route-map))

(defun masaistudio-site-generator--resolve-id-links-in-buffer (route-map)
  "一時バッファ内の [[id:UUID][ラベル]] を、公開対象なら内部URLリンクへ、非公開なら平文ラベルへ変換する。"
  (goto-char (point-min))
  (while (re-search-forward "\\[\\[id:\\([^]\n]+\\)\\]\\(?:\\[\\([^]\n]+\\)\\]\\)?\\]" nil t)
    (let* ((id (match-string 1))
           (label (or (match-string 2) id))
           (target-url (cdr (assoc id route-map))))
      (if target-url
          (replace-match (format "[[%s][%s]]" target-url label) t t)
        (replace-match label t t)))))

(defun masaistudio-site-generator--bundle-images-in-buffer (orig-dir bundle-dir)
  "一時バッファ内のローカル画像リンク [[file:...]] を検出し、BUNDLE-DIR へコピーして相対ファイル名へ書き換える。"
  (goto-char (point-min))
  (while (re-search-forward "\\[\\[file:\\([^]\n]+\\.\\(?:png\\|jpe?g\\|gif\\|svg\\|webp\\)\\)\\]\\(?:\\[[^]\n]*\\]\\)?\\]" nil t)
    (let* ((rel-img (match-string 1))
           (src-img (expand-file-name rel-img orig-dir))
           (img-filename (file-name-nondirectory src-img)))
      (when (file-exists-p src-img)
        (unless (file-directory-p bundle-dir)
          (make-directory bundle-dir t))
        (copy-file src-img (expand-file-name img-filename bundle-dir) t)
        (replace-match (format "[[file:%s]]" img-filename) t t)))))

              ;;; ============================================================================
              ;;; 4. Zola フロントマター生成 ＆ Markdown 変換エンジン
              ;;; ============================================================================
(defun masaistudio-site-generator--format-toml-frontmatter (entry is-section)
  "ENTRY のメタデータから Zola 用の TOML フロントマター（+++ ... +++）を生成する。"
  (let* ((title (plist-get entry :title))
         (date (plist-get entry :date))
         (updated (plist-get entry :updated))
         (desc (plist-get entry :description))
         (template (plist-get entry :template))
         (sort-by (plist-get entry :sort-by))
         (ov-date (plist-get entry :news-override-date))
         (ov-text (plist-get entry :news-override-text))
         (lines (list "+++"
            	      (format "title = %S" title))))
    (if is-section
        (progn
          (when sort-by
            (setq lines (append lines (list (format "sort_by = %S" sort-by)))))
          (when template
            (setq lines (append lines (list (format "template = %S" template)))))
          (when (or desc ov-date ov-text)
            (setq lines (append lines (list "" "[extra]")))
            (when desc
              (setq lines (append lines (list (format "description = %S" desc)))))
            (when ov-date
              (setq lines (append lines (list (format "news_override_date = %S" ov-date)))))
            (when ov-text
              (setq lines (append lines (list (format "news_override_text = %S" ov-text)))))))
      ;; 通常ページ
      (when date
        (setq lines (append lines (list (format "date = %s" date)))))
      (when updated
        (setq lines (append lines (list (format "updated = %s" updated)))))
      (when desc
        (setq lines (append lines (list (format "description = %S" desc)))))
      (when template
        (setq lines (append lines (list (format "template = %S" template))))))
    (setq lines (append lines (list "+++" "")))
    (mapconcat #'identity lines "\n")))
(defun masaistudio-site-generator--convert-org-to-zola-md (org-body preamble footnotes orig-dir bundle-dir route-map)
  "ORG-BODY を隔離バッファで展開し、Zola 互換の Markdown 文字列へ変換する。"
  (with-temp-buffer
    (setq default-directory orig-dir)
    (insert preamble "\n\n" org-body)
    (when (and footnotes (not (string-empty-p footnotes)))
      (insert "\n\n" footnotes "\n"))
    (org-mode)
    (org-set-regexps-and-options)
    ;; [[id:...]] リンクの解決と、画像の Page Bundle 同梱コピー
    (masaistudio-site-generator--resolve-id-links-in-buffer route-map)
    (masaistudio-site-generator--bundle-images-in-buffer orig-dir bundle-dir)
    ;; ox-md バックエンドで body-only の Markdown を生成（my-ebook.el のルビフックも自動発火）
    (let ((org-export-show-temporary-export-buffer nil)
          (org-export-with-toc nil)
          (org-export-with-title nil)
          (org-export-with-section-numbers nil)
          (org-md-headline-style 'atx))
      (string-trim (org-export-as 'md nil nil t)))))

              ;;; ============================================================================
              ;;; 5. 構造化目次ファイルの走査 ＆ 一括ビルド
              ;;; ============================================================================
(defun masaistudio-site-generator--collect-sitemap-entries (sitemap-buf)
  "SITEMAP-BUF 内の `:EXPORT_FILE_NAME:' を持つ全見出しを走査し、エントリリストを返す。"
  (with-current-buffer sitemap-buf
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (point-min))
        (let ((entries nil))
          (unless (org-at-heading-p)
            (outline-next-heading))
          (while (and (not (eobp)) (org-at-heading-p))
            (let* ((pom (point))
            	   (tags (org-get-tags nil t)))
              (if (member "noexport" tags)
            	  (org-end-of-subtree t t)
            	(let ((export-name (masaistudio-site-generator--get-prop pom "EXPORT_FILE_NAME")))
            	  (when (and export-name (not (string-empty-p (string-trim export-name))))
            	    (let* ((raw-title (substring-no-properties (org-get-heading t t t t)))
            		   (body-beg (save-excursion (org-end-of-meta-data t) (point)))
            		   (body-end (save-excursion
            			       (goto-char pom)
            			       (if (outline-next-heading) (point) (point-max))))
            		   (direct-body (if (< body-beg body-end)
            				    (string-trim (buffer-substring-no-properties body-beg body-end))
            				  ""))
            		   (inc-spec (masaistudio-site-generator--parse-include-directive direct-body)))
            	      (push (list :title raw-title
            			  :export-file-name (string-trim export-name)
            			  :date (masaistudio-site-generator--get-prop pom "EXPORT_DATE")
            			  :updated (masaistudio-site-generator--get-prop pom "EXPORT_UPDATED")
            			  :description (masaistudio-site-generator--get-prop pom "EXPORT_DESCRIPTION")
            			  :template (masaistudio-site-generator--get-prop pom "EXPORT_TEMPLATE")
            			  :sort-by (masaistudio-site-generator--get-prop pom "EXPORT_SORT_BY")
            			  :news-override-date (masaistudio-site-generator--get-prop pom "EXPORT_NEWS_OVERRIDE_DATE")
            			  :news-override-text (masaistudio-site-generator--get-prop pom "EXPORT_NEWS_OVERRIDE_TEXT")
            			  :include inc-spec
            			  :direct-body direct-body)
            		    entries))))
            	(goto-char pom)
            	(outline-next-heading))))
          (nreverse entries))))))
(defun masaistudio-site-generator--build-zola (sitemap-buf)
  "SITEMAP-BUF の内容をもとに、Zola サイトの content/ 配下へ一括出力する。"
  (let* ((site-root (expand-file-name masaistudio-site-generator/site-root))
         (content-dir (expand-file-name "content/" site-root))
         (sitemap-dir (file-name-directory (or (buffer-file-name sitemap-buf) default-directory)))
         (entries (masaistudio-site-generator--collect-sitemap-entries sitemap-buf))
         (route-map (masaistudio-site-generator--build-id-route-map entries))
         (count 0))
    (unless (file-directory-p content-dir)
      (make-directory content-dir t))
    (dolist (entry entries)
      (let* ((export-name (plist-get entry :export-file-name))
             (is-section (string-suffix-p "_index" export-name))
             (inc-spec (plist-get entry :include))
             (direct-body (plist-get entry :direct-body))
             ;; セクションは .../category/_index.md、通常ページは Page Bundle として .../slug/index.md に出力
             (target-md (if is-section
            		    (expand-file-name (concat export-name ".md") content-dir)
            		  (expand-file-name (concat export-name "/index.md") content-dir)))
             (bundle-dir (file-name-directory target-md))
             (frontmatter (masaistudio-site-generator--format-toml-frontmatter entry is-section))
             (md-body ""))
        (unless (file-directory-p bundle-dir)
          (make-directory bundle-dir t))
        (cond
         ;; #+INCLUDE: がある場合
         (inc-spec
          (let* ((inc-file (plist-get inc-spec :file)))
            (if (string-suffix-p ".md" (downcase inc-file))
                ;; Markdownファイルの場合はそのまま読み込み（先頭の # 大見出しがあれば重複防止で除去）
                (with-temp-buffer
                  (unless (file-exists-p inc-file)
                    (user-error "INCLUDE 先のファイルが見つかりません: %s" inc-file))
                  (insert-file-contents inc-file)
                  (goto-char (point-min))
                  (when (looking-at "^#[ \t]+.+\n+")
                    (replace-match ""))
                  (setq md-body (string-trim (buffer-string))))
              ;; Orgファイルの場合は通常通り変換
              (let ((src-bundle (masaistudio-site-generator--extract-source-bundle inc-spec)))
                (setq md-body
                      (masaistudio-site-generator--convert-org-to-zola-md
                       (plist-get src-bundle :body)
                       (plist-get src-bundle :preamble)
                       (plist-get src-bundle :footnotes)
                       (plist-get src-bundle :orig-dir)
                       bundle-dir
                       route-map))))))

         ;; 目次ファイル内に直接本文が書かれている場合
         ((not (string-empty-p direct-body))
          (setq md-body
        	(masaistudio-site-generator--convert-org-to-zola-md
  		 direct-body "" "" sitemap-dir bundle-dir route-map))))

  	;; Zola (Tera) が本文中の {{ ... }} をショートコードと誤認するのを防ぐ
  	(setq md-body (replace-regexp-in-string "{{" "&#123;&#123;" md-body t t))
  	(with-temp-file target-md
  	  (insert frontmatter)
  	  (unless (string-empty-p md-body)
  	    (insert "\n" md-body "\n")))

  	(with-temp-file target-md
  	  (insert frontmatter)
  	  (unless (string-empty-p md-body)
            (insert "\n" md-body "\n")))
        (cl-incf count)))
    (message "masaistudio-site-generator: Zola 向けに %d 件のセクション/ページを出力しました。" count)))
              ;;;###autoload
(defun masaistudio-site-generator/build ()
  "構造化目次ファイルから静的サイト（Zola 等）を一括ビルドする。"
  (interactive)
  (let* ((target-buf
          (cond
           ((and masaistudio-site-generator/sitemap-file
            	 (file-exists-p (expand-file-name masaistudio-site-generator/sitemap-file)))
            (find-file-noselect (expand-file-name masaistudio-site-generator/sitemap-file)))
           ((derived-mode-p 'org-mode)
            (current-buffer))
           (t
            (find-file-noselect (read-file-name "構造化目次ファイルを選択: " "~/org-roam/" nil t))))))
    (pcase masaistudio-site-generator/backend
      ('zola (masaistudio-site-generator--build-zola target-buf))
      ('org-publish (user-error "org-publish バックエンドは今後のバージョンで実装予定です"))
      (_ (user-error "未対応のバックエンドです: %s" masaistudio-site-generator/backend)))))

          ;;;###autoload
(defalias 'masaistudio-site-generator #'masaistudio-site-generator/build)

              ;;; ============================================================================
              ;;; 6. ローカルプレビューサーバー管理コマンド
              ;;; ============================================================================
              ;;;###autoload
(defun masaistudio-site-generator/preview ()
  "ローカルプレビューサーバー（zola serve）を起動し、ブラウザで開く。"
  (interactive)
  (let* ((default-directory (expand-file-name masaistudio-site-generator/site-root))
         (proc (get-process "zola-serve"))
         (port-str (number-to-string masaistudio-site-generator/preview-port))
         (url (format "http://127.0.0.1:%s" port-str)))
    (unless (process-live-p proc)
      (when proc (delete-process proc))
      (let ((new-proc (start-process "zola-serve" "zola-serve" "zola" "serve" "--port" port-str)))
        (set-process-query-on-exit-flag new-proc nil)))
    (browse-url url)))
              ;;;###autoload
(defun masaistudio-site-generator/preview-stop ()
  "起動中のローカルプレビューサーバーを停止する。"
  (interactive)
  (let ((proc (get-process "zola-serve")))
    (if proc
        (progn
          (delete-process proc)
          (message "Zolaサーバーを停止しました。"))
      (message "Zolaサーバーは起動していません。"))))
(provide 'masaistudio-site-generator)
              ;;; masaistudio-site-generator.el ends here
