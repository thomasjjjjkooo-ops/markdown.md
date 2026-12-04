import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

final class LocalAssetSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "markdown-local"
    static let documentBaseURL = URL(string: "\(scheme)://document/")!
    static let assetsBaseURL = URL(string: "\(scheme)://assets/")!

    var baseDirectoryURL: URL?

    init(baseDirectoryURL: URL? = nil) {
        self.baseDirectoryURL = baseDirectoryURL?.standardizedFileURL
    }

    static var hasBundledAssets: Bool {
        resolveBundledAssetURL(relativePath: "katex/katex.min.js") != nil
            && resolveBundledAssetURL(relativePath: "highlight/highlight.min.js") != nil
    }

    static func resolveBundledAssetURL(relativePath rawPath: String) -> URL? {
        let cleaned = rawPath.hasPrefix("/") ? String(rawPath.dropFirst()) : rawPath
        guard !cleaned.isEmpty, !cleaned.contains("..") else { return nil }

        let filename = (cleaned as NSString).lastPathComponent
        let stem = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension

        // 1. Direct subpath under Bundle.main/Resources/WebAssets/
        if let resourceURL = Bundle.main.resourceURL {
            let direct = resourceURL
                .appendingPathComponent("WebAssets")
                .appendingPathComponent(cleaned)
                .standardizedFileURL
            if FileManager.default.fileExists(atPath: direct.path) {
                return direct
            }

            // Map versioned paths (e.g. katex@0.17.0/..., highlight.js/11.11.1/..., mermaid@11/...)
            let normalizedSubpaths = [
                "katex/\(filename)",
                "katex/fonts/\(filename)",
                "highlight/\(filename)",
                "mermaid/\(filename)",
            ]
            for subpath in normalizedSubpaths {
                let candidate = resourceURL
                    .appendingPathComponent("WebAssets")
                    .appendingPathComponent(subpath)
                    .standardizedFileURL
                if FileManager.default.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }

        // 2. Flattened Bundle.main resources (Xcode PBXFileSystemSynchronizedRootGroup default)
        if !stem.isEmpty, let flat = Bundle.main.url(forResource: stem, withExtension: ext.isEmpty ? nil : ext) {
            return flat
        }

        return nil
    }

    func resolveLocalFileURL(for requestURL: URL) -> URL? {
        guard requestURL.scheme?.lowercased() == Self.scheme else { return nil }

        let rawPath = requestURL.path
        let relativePath = rawPath.hasPrefix("/") ? String(rawPath.dropFirst()) : rawPath
        guard !relativePath.isEmpty else { return nil }

        if requestURL.host?.lowercased() == "assets" {
            return Self.resolveBundledAssetURL(relativePath: relativePath)
        }

        guard let baseDirectoryURL else { return nil }

        let resolvedBase = baseDirectoryURL.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = baseDirectoryURL
            .appendingPathComponent(relativePath)
            .standardizedFileURL
            .resolvingSymlinksInPath()

        let basePrefix = resolvedBase.path.hasSuffix("/") ? resolvedBase.path : resolvedBase.path + "/"
        guard candidate.path.hasPrefix(basePrefix) || candidate.path == resolvedBase.path else {
            return nil
        }

        return candidate
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url,
              let fileURL = resolveLocalFileURL(for: requestURL),
              FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL)
        else {
            urlSchemeTask.didFailWithError(CocoaError(.fileReadNoSuchFile))
            return
        }

        let mimeType = Self.mimeType(for: fileURL)
        let response = URLResponse(
            url: requestURL,
            mimeType: mimeType,
            expectedContentLength: data.count,
            textEncodingName: mimeType.hasPrefix("text/") || mimeType.contains("javascript") ? "utf-8" : nil
        )
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    private static func mimeType(for fileURL: URL) -> String {
        switch fileURL.pathExtension.lowercased() {
        case "js", "mjs": return "application/javascript"
        case "css": return "text/css"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ttf": return "font/ttf"
        case "svg": return "image/svg+xml"
        default:
            return UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType
                ?? "application/octet-stream"
        }
    }
}

struct MarkdownPreviewView: NSViewRepresentable {
    let markdown: String
    let baseURL: URL?
    let preferences: AppAppearancePreferences

    func makeNSView(context: Context) -> MarkdownPreviewScrollView {
        let view = MarkdownPreviewScrollView()
        view.update(markdown: markdown, baseURL: baseURL, preferences: preferences)
        return view
    }

    func updateNSView(_ view: MarkdownPreviewScrollView, context: Context) {
        view.update(markdown: markdown, baseURL: baseURL, preferences: preferences)
    }
}

enum MarkdownHTMLDocumentBuilder {
    static func build(
        markdown: String,
        preferences: AppAppearancePreferences,
        interactive: Bool = true,
        useLocalAssets: Bool? = nil
    ) -> String {
        let renderer = MarkdownRenderer(
            preserveSoftBreaks: preferences.preservePreviewSoftBreaks,
            allowRawHTML: preferences.allowRawHTML,
            includeSourceLines: interactive
        )
        let body = renderer.render(markdown)
        let resolvedLocal = useLocalAssets ?? (interactive && LocalAssetSchemeHandler.hasBundledAssets)
        return wrap(
            body: body,
            preferences: preferences,
            interactive: interactive,
            useLocalAssets: resolvedLocal
        )
    }

    private static func wrap(
        body: String,
        preferences: AppAppearancePreferences,
        interactive: Bool,
        useLocalAssets: Bool
    ) -> String {
        let isDark = AppSettings.isDarkColor(preferences.previewBackgroundColor)
        let textColor = AppSettings.cssColorString(from: preferences.previewTextColor)
        let mutedColor = AppSettings.cssColorString(from: preferences.previewMutedTextColor)
        let backgroundColor = AppSettings.cssColorString(from: preferences.previewBackgroundColor)
        let surfaceColor = AppSettings.cssColorString(from: preferences.previewSurfaceColor)
        let codeBackgroundColor = AppSettings.cssColorString(from: preferences.previewCodeBackgroundColor)
        let borderColor = AppSettings.cssColorString(from: preferences.previewBorderColor)
        let linkColor = AppSettings.cssColorString(from: preferences.previewLinkColor)
        let baseFontSize = Int(round(max(8, min(preferences.previewFontSize, 72))))
        let hljsTheme = isDark ? "github-dark.min.css" : "github.min.css"
        let mermaidTheme = isDark ? "dark" : "default"
        let colorScheme = isDark ? "dark" : "light"

        let assetScheme = LocalAssetSchemeHandler.scheme
        let katexCSSURL: String
        let katexJSURL: String
        let hljsCSSURL: String
        let hljsJSURL: String
        let mermaidScriptURL: String
        let csp: String

        if useLocalAssets {
            katexCSSURL = "\(assetScheme)://assets/katex@0.17.0/katex.min.css"
            katexJSURL = "\(assetScheme)://assets/katex@0.17.0/katex.min.js"
            hljsCSSURL = "\(assetScheme)://assets/highlight.js/11.11.1/styles/\(hljsTheme)"
            hljsJSURL = "\(assetScheme)://assets/highlight.js/11.11.1/highlight.min.js"
            mermaidScriptURL = "\(assetScheme)://assets/mermaid@11/mermaid.min.js"
            csp = "default-src 'none'; img-src https: http: data: file: \(assetScheme):; style-src 'unsafe-inline' \(assetScheme):; font-src \(assetScheme): data:; script-src 'unsafe-inline' \(assetScheme):; connect-src 'none';"
        } else {
            katexCSSURL = "https://cdn.jsdelivr.net/npm/katex@0.17.0/dist/katex.min.css"
            katexJSURL = "https://cdn.jsdelivr.net/npm/katex@0.17.0/dist/katex.min.js"
            hljsCSSURL = "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.11.1/styles/\(hljsTheme)"
            hljsJSURL = "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.11.1/highlight.min.js"
            mermaidScriptURL = "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs"
            csp = "default-src 'none'; img-src https: http: data: file: \(assetScheme):; style-src 'unsafe-inline' https://cdn.jsdelivr.net https://cdnjs.cloudflare.com; font-src https://cdn.jsdelivr.net data:; script-src 'unsafe-inline' https://cdn.jsdelivr.net https://cdnjs.cloudflare.com; connect-src 'none';"
        }

        let themePresetCSS = preferences.resolvedThemePreviewCSS
        let customCSS = preferences.resolvedCustomPreviewCSS
        let themeStyleTag = themePresetCSS.isEmpty
            ? ""
            : "\n<style id=\"theme-preset-css\">\n\(themePresetCSS)\n</style>"
        let customStyleTag = customCSS.isEmpty
            ? ""
            : "\n<style id=\"custom-preview-css\">\n\(customCSS)\n</style>"

        let interactionScript = interactive
            ? webInteractionScript(mermaidTheme: mermaidTheme, mermaidScriptURL: mermaidScriptURL, isLocalMermaid: useLocalAssets)
            : exportInteractionScript(mermaidTheme: mermaidTheme, mermaidScriptURL: mermaidScriptURL, isLocalMermaid: useLocalAssets)

        return """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="\(csp)">
        <link rel="stylesheet" href="\(katexCSSURL)" crossorigin="anonymous">
        <link rel="stylesheet" href="\(hljsCSSURL)" crossorigin="anonymous">
        <script defer src="\(katexJSURL)" crossorigin="anonymous"></script>
        <script defer src="\(hljsJSURL)" crossorigin="anonymous"></script>
        <style>
        :root {
            color-scheme: \(colorScheme);
            --md-bg: \(backgroundColor);
            --md-text: \(textColor);
            --md-muted: \(mutedColor);
            --md-surface: \(surfaceColor);
            --md-code-bg: \(codeBackgroundColor);
            --md-border: \(borderColor);
            --md-link: \(linkColor);
            --md-font-body: \(preferences.previewFontCSSStack);
            --md-font-size: \(baseFontSize)px;
        }
        * { box-sizing: border-box; }
        html { background: \(backgroundColor); min-height: 100%; }
        body {
            max-width: 980px;
            margin: 0 auto;
            padding: 24px 28px 56px;
            font-family: \(preferences.previewFontCSSStack);
            font-size: \(baseFontSize)px;
            line-height: 1.72;
            color: \(textColor);
            background: \(backgroundColor);
            overflow-wrap: anywhere;
        }
        h1, h2, h3, h4, h5, h6 { line-height: 1.25; font-weight: 680; margin: 1.45em 0 .58em; }
        h1, h2 { padding-bottom: .25em; border-bottom: 1px solid \(borderColor); }
        h1 { font-size: 1.95em; } h2 { font-size: 1.52em; } h3 { font-size: 1.26em; }
        p, ul, ol, blockquote, pre, table { margin: 0 0 1.08em; }
        a { color: \(linkColor); text-decoration: none; }
        a:hover { text-decoration: underline; }
        a.wikilink {
            color: \(linkColor);
            border-bottom: 1px dashed \(linkColor);
            background: \(surfaceColor);
            padding: .05em .34em;
            border-radius: 4px;
            text-decoration: none;
        }
        a.wikilink:hover { filter: brightness(1.12); text-decoration: none; }
        code, pre { font-family: "SF Mono", Menlo, Monaco, monospace; }
        code { background: \(codeBackgroundColor); border-radius: 5px; padding: .12em .34em; font-size: .92em; }
        pre { background: \(surfaceColor); border: 1px solid \(borderColor); border-radius: 11px; padding: 14px 16px; overflow: auto; }
        pre code { background: transparent; padding: 0; }
        blockquote { border-left: 4px solid \(borderColor); color: \(mutedColor); padding: .2em 0 .2em 1em; }
        hr { border: 0; border-top: 1px solid \(borderColor); margin: 1.7em 0; }
        img { max-width: 100%; height: auto; border-radius: 9px; cursor: zoom-in; transition: opacity .15s ease; }
        img:hover { opacity: .94; }
        table { border-collapse: collapse; width: 100%; display: block; overflow-x: auto; }
        th, td { padding: .66em .8em; border: 1px solid \(borderColor); text-align: left; vertical-align: top; }
        th { background: \(surfaceColor); font-weight: 650; }
        .footnotes { color: \(mutedColor); font-size: .94em; }
        .math-display { overflow-x: auto; padding: .5em 0; text-align: center; }
        .math-inline { white-space: nowrap; }
        .mermaid { color: \(textColor); background: \(surfaceColor); text-align: center; }
        .raw-html::before { content: "Raw HTML"; display: block; color: \(mutedColor); font: 11px \(preferences.previewFontCSSStack); margin-bottom: 8px; }
        .task-checkbox { margin: 0 .42em 0 -1.35em; accent-color: \(linkColor); }
        li:has(> .task-checkbox) { list-style: none; }
        .linked-highlight { background: rgba(255, 208, 72, .28); border-radius: 4px; outline: 2px solid rgba(255, 208, 72, .18); }
        ::highlight(linked-selection) { background: rgba(255, 208, 72, .34); color: inherit; }
        .render-warning { color: #e0a100; border: 1px solid currentColor; border-radius: 7px; padding: 6px 9px; font-size: .85em; }
        .md-lightbox {
            position: fixed; inset: 0; z-index: 9999;
            background: rgba(0, 0, 0, .86);
            backdrop-filter: blur(8px);
            display: flex; flex-direction: column; align-items: center; justify-content: center;
            padding: 24px; cursor: zoom-out;
        }
        .md-lightbox-img {
            max-width: 92vw; max-height: 82vh;
            border-radius: 10px; box-shadow: 0 20px 60px rgba(0,0,0,.55);
            cursor: zoom-in; transition: transform .2s ease;
        }
        .md-lightbox-img.zoomed {
            max-width: none; max-height: none; cursor: zoom-out;
            transform: scale(1.35);
        }
        .md-lightbox-caption {
            margin-top: 12px; color: rgba(255,255,255,.85);
            font-size: 13px; text-align: center; max-width: 80vw;
        }
        .md-lightbox-close {
            position: fixed; top: 16px; right: 18px;
            width: 34px; height: 34px; border-radius: 17px;
            border: 1px solid rgba(255,255,255,.28);
            background: rgba(30,30,30,.72); color: #fff;
            font-size: 18px; line-height: 1; cursor: pointer;
        }
        @media print {
            html, body { max-width: none; padding: 0; color: #111; background: #fff; }
            pre, th { background: #f6f8fa; border-color: #d0d7de; }
            code { background: #f3f4f6; color: #111; }
            td, th { border-color: #d0d7de; }
            blockquote { color: #57606a; border-left-color: #d0d7de; }
            a { color: #0969da; }
            .md-lightbox { display: none !important; }
        }
        </style>\(themeStyleTag)\(customStyleTag)
        </head>
        <body>\(body)
        \(interactionScript)
        </body>
        </html>
        """
    }

    private static func mermaidLoaderSnippet(mermaidTheme: String, mermaidScriptURL: String, isLocalMermaid: Bool) -> String {
        if isLocalMermaid {
            return """
              try {
                if (document.querySelector('.mermaid')) {
                  await new Promise((resolve, reject) => {
                    if (window.mermaid) { resolve(); return; }
                    const s = document.createElement('script');
                    s.src = '\(mermaidScriptURL)';
                    s.onload = resolve;
                    s.onerror = reject;
                    document.head.appendChild(s);
                  });
                  if (window.mermaid) {
                    window.mermaid.initialize({startOnLoad: false, securityLevel: 'strict', theme: '\(mermaidTheme)'});
                    await window.mermaid.run({querySelector: '.mermaid', suppressErrors: true});
                  }
                }
              } catch (_) {}
            """
        }
        return """
          try {
            if (document.querySelector('.mermaid')) {
              const mod = await import('\(mermaidScriptURL)');
              mod.default.initialize({startOnLoad: false, securityLevel: 'strict', theme: '\(mermaidTheme)'});
              await mod.default.run({querySelector: '.mermaid', suppressErrors: true});
            }
          } catch (_) {}
        """
    }

    private static func exportInteractionScript(mermaidTheme: String, mermaidScriptURL: String, isLocalMermaid: Bool) -> String {
        let mermaidBlock = mermaidLoaderSnippet(
            mermaidTheme: mermaidTheme,
            mermaidScriptURL: mermaidScriptURL,
            isLocalMermaid: isLocalMermaid
        )
        return """
        <script>
        window.addEventListener('load', async () => {
          try {
            if (window.katex) {
              document.querySelectorAll('.math[data-tex]').forEach((element) => {
                katex.render(element.dataset.tex || '', element, {displayMode: element.classList.contains('math-display'), throwOnError: false, trust: false});
              });
            }
          } catch (_) {}
          try {
            if (window.hljs) hljs.highlightAll();
          } catch (_) {}
        \(mermaidBlock)
          const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.exportReady;
          if (handler) handler.postMessage({ready: true});
        });
        </script>
        """
    }

    private static func webInteractionScript(mermaidTheme: String, mermaidScriptURL: String, isLocalMermaid: Bool) -> String {
        let mermaidBlock = mermaidLoaderSnippet(
            mermaidTheme: mermaidTheme,
            mermaidScriptURL: mermaidScriptURL,
            isLocalMermaid: isLocalMermaid
        )
        return """
        <script>
        const post = (name, value) => {
          const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers[name];
          if (handler) handler.postMessage(value);
        };

        window.highlightMarkdownText = (text, ratio) => {
          if (window.CSS && CSS.highlights) CSS.highlights.delete('linked-selection');
          document.querySelectorAll('.linked-highlight').forEach((node) => node.classList.remove('linked-highlight'));
          if (!text) return;
          const nodes = [];
          const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
            acceptNode(node) { return node.parentElement && !['SCRIPT','STYLE'].includes(node.parentElement.tagName) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT; }
          });
          while (walker.nextNode()) {
            const value = walker.currentNode.nodeValue || '';
            let start = value.toLocaleLowerCase().indexOf(String(text).toLocaleLowerCase());
            while (start >= 0) {
              const rect = walker.currentNode.parentElement.getBoundingClientRect();
              const yRatio = Math.max(0, Math.min(1, (rect.top + window.scrollY) / Math.max(document.documentElement.scrollHeight, 1)));
              nodes.push({node: walker.currentNode, start, distance: Math.abs(yRatio - Number(ratio || 0))});
              start = value.toLocaleLowerCase().indexOf(String(text).toLocaleLowerCase(), start + 1);
            }
          }
          nodes.sort((a, b) => a.distance - b.distance);
          if (nodes.length) {
            const best = nodes[0];
            const range = new Range();
            range.setStart(best.node, best.start);
            range.setEnd(best.node, Math.min(best.start + String(text).length, best.node.nodeValue.length));
            if (window.CSS && CSS.highlights) CSS.highlights.set('linked-selection', new Highlight(range));
            best.node.parentElement.scrollIntoView({block: 'center', behavior: 'smooth'});
          } else {
            const blocks = [...document.querySelectorAll('p,li,h1,h2,h3,h4,h5,h6,blockquote,pre,td')];
            const match = blocks.find((node) => node.textContent.toLocaleLowerCase().includes(String(text).toLocaleLowerCase()));
            if (match) { match.classList.add('linked-highlight'); match.scrollIntoView({block: 'center', behavior: 'smooth'}); }
          }
        };
        window.clearMarkdownHighlight = () => window.highlightMarkdownText('', 0);
        window.restoreMarkdownScroll = (ratio) => {
          suppressScrollSyncUntil = Date.now() + 220;
          window.scrollTo(0, Number(ratio || 0) * Math.max(document.documentElement.scrollHeight - innerHeight, 0));
        };

        // Bidirectional source-line scroll synchronization
        let suppressScrollSyncUntil = 0;
        const collectSourceElements = () => {
          return [...document.querySelectorAll('[data-source-line]')]
            .map((el) => ({ el, line: Number(el.dataset.sourceLine || 0), top: el.getBoundingClientRect().top + window.scrollY }))
            .filter((item) => item.line > 0)
            .sort((a, b) => a.line - b.line);
        };

        window.syncPreviewToLine = (targetLine) => {
          const line = Number(targetLine || 1);
          const anchors = collectSourceElements();
          if (!anchors.length) return;
          suppressScrollSyncUntil = Date.now() + 200;
          if (line <= anchors[0].line) {
            window.scrollTo(0, 0);
            return;
          }
          let prev = anchors[0];
          let next = null;
          for (const item of anchors) {
            if (item.line <= line) {
              prev = item;
            } else {
              next = item;
              break;
            }
          }
          let targetY = prev.top;
          if (next && next.line > prev.line) {
            const frac = (line - prev.line) / (next.line - prev.line);
            targetY = prev.top + (next.top - prev.top) * frac;
          }
          const maxScroll = Math.max(document.documentElement.scrollHeight - window.innerHeight, 0);
          window.scrollTo(0, Math.max(0, Math.min(targetY - 18, maxScroll)));
        };

        let scrollSyncFrame = null;
        window.addEventListener('scroll', () => {
          if (Date.now() < suppressScrollSyncUntil) return;
          if (scrollSyncFrame) return;
          scrollSyncFrame = requestAnimationFrame(() => {
            scrollSyncFrame = null;
            if (Date.now() < suppressScrollSyncUntil) return;
            const anchors = collectSourceElements();
            if (!anchors.length) return;
            const currentY = window.scrollY + 18;
            let prev = anchors[0];
            let next = null;
            for (const item of anchors) {
              if (item.top <= currentY) {
                prev = item;
              } else {
                next = item;
                break;
              }
            }
            let line = prev.line;
            if (next && next.top > prev.top) {
              const frac = Math.max(0, Math.min(1, (currentY - prev.top) / (next.top - prev.top)));
              line = prev.line + (next.line - prev.line) * frac;
            }
            post('scrollSync', { line });
          });
        }, { passive: true });

        // Image Lightbox
        const closeLightbox = () => {
          const existing = document.getElementById('md-lightbox');
          if (existing) existing.remove();
        };
        document.addEventListener('click', (event) => {
          const img = event.target.closest('img');
          if (!img || img.closest('#md-lightbox')) return;
          event.preventDefault();
          closeLightbox();
          const overlay = document.createElement('div');
          overlay.id = 'md-lightbox';
          overlay.className = 'md-lightbox';

          const closeBtn = document.createElement('button');
          closeBtn.className = 'md-lightbox-close';
          closeBtn.textContent = '×';
          closeBtn.setAttribute('aria-label', 'Close');
          closeBtn.onclick = (e) => { e.stopPropagation(); closeLightbox(); };

          const previewImg = document.createElement('img');
          previewImg.className = 'md-lightbox-img';
          previewImg.src = img.currentSrc || img.src;
          previewImg.alt = img.alt || '';
          previewImg.onclick = (e) => {
            e.stopPropagation();
            previewImg.classList.toggle('zoomed');
          };

          const caption = document.createElement('div');
          caption.className = 'md-lightbox-caption';
          const dims = img.naturalWidth && img.naturalHeight ? ` (${img.naturalWidth} × ${img.naturalHeight})` : '';
          caption.textContent = (img.alt || img.title || 'Image') + dims;

          overlay.onclick = closeLightbox;
          overlay.appendChild(closeBtn);
          overlay.appendChild(previewImg);
          overlay.appendChild(caption);
          document.body.appendChild(overlay);
        });
        document.addEventListener('keydown', (event) => {
          if (event.key === 'Escape') closeLightbox();
        });

        let selectionTimer;
        document.addEventListener('selectionchange', () => {
          clearTimeout(selectionTimer);
          selectionTimer = setTimeout(() => {
            const selection = window.getSelection();
            const text = selection ? selection.toString() : '';
            if (!text) { post('selection', {text: '', ratio: 0}); return; }
            const range = selection.getRangeAt(0);
            const rect = range.getBoundingClientRect();
            const ratio = Math.max(0, Math.min(1, (rect.top + window.scrollY) / Math.max(document.documentElement.scrollHeight, 1)));
            post('selection', {text, ratio});
          }, 80);
        });
        document.addEventListener('change', (event) => {
          const checkbox = event.target.closest('.task-checkbox');
          if (checkbox) post('task', {index: Number(checkbox.dataset.taskIndex), checked: checkbox.checked});
        });

        const enhanceContent = async () => {
          try {
            if (window.katex) {
              document.querySelectorAll('.math[data-tex]').forEach((element) => {
                katex.render(element.dataset.tex || '', element, {displayMode: element.classList.contains('math-display'), throwOnError: false, trust: false});
              });
            }
          } catch (_) {}
          try {
            if (window.hljs) hljs.highlightAll();
          } catch (_) {}
        \(mermaidBlock)
          post('ready', {text: document.body.innerText || '', height: document.documentElement.scrollHeight});
        };

        if (document.readyState === 'complete') {
          enhanceContent();
        } else {
          window.addEventListener('load', enhanceContent);
        }
        </script>
        """
    }
}

final class MarkdownPreviewScrollView: NSView, WKNavigationDelegate, WKScriptMessageHandler {
    var onSelectionChange: ((NSRange) -> Void)?
    var onTaskToggle: ((Int, Bool) -> Void)?
    var onScrollLineChange: ((Double) -> Void)?
    var onWikiLinkClick: ((String) -> Void)?
    private(set) var plainText = ""

    private let webView: WKWebView
    private let assetSchemeHandler = LocalAssetSchemeHandler()
    private var scriptMessageHandler: PreviewScriptMessageHandler?
    private var markdown = ""
    private var baseURL: URL?
    private var preferences = AppAppearancePreferences.defaults
    private var renderWorkItem: DispatchWorkItem?
    private var pendingScrollRatio = 0.0
    private var hasRenderedOnce = false
    private let scriptMessageNames = ["selection", "task", "ready", "scrollSync"]

    override init(frame frameRect: NSRect) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.setURLSchemeHandler(assetSchemeHandler, forURLScheme: LocalAssetSchemeHandler.scheme)
        webView = WKWebView(frame: frameRect, configuration: configuration)
        super.init(frame: frameRect)
        let scriptMessageHandler = PreviewScriptMessageHandler(target: self)
        self.scriptMessageHandler = scriptMessageHandler
        for name in scriptMessageNames {
            configuration.userContentController.add(scriptMessageHandler, name: name)
        }
        webView.navigationDelegate = self
        webView.underPageBackgroundColor = preferences.previewBackgroundColor
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
        setAccessibilityLabel(AppSettings.currentLanguage == AppLanguage.english ? "Markdown Preview" : "Markdown 预览")
        setAccessibilityIdentifier("markdown.preview")
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        renderWorkItem?.cancel()
        for name in scriptMessageNames {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: name)
        }
    }

    override func layout() {
        super.layout()
        webView.frame = bounds
    }

    func update(markdown: String, baseURL: URL?, preferences: AppAppearancePreferences) {
        guard !hasRenderedOnce || self.markdown != markdown || self.baseURL != baseURL || self.preferences != preferences else { return }
        let isFirstRender = !hasRenderedOnce
        hasRenderedOnce = true
        self.markdown = markdown
        self.baseURL = baseURL
        self.preferences = preferences
        assetSchemeHandler.baseDirectoryURL = baseURL?.standardizedFileURL
        webView.underPageBackgroundColor = preferences.previewBackgroundColor
        plainText = MarkdownTextUtilities.plainText(from: markdown)
        renderWorkItem?.cancel()

        if isFirstRender {
            renderNow()
            return
        }

        webView.evaluateJavaScript("window.scrollY / Math.max(document.documentElement.scrollHeight - innerHeight, 1)") { [weak self] value, _ in
            if let ratio = value as? Double, ratio.isFinite {
                self?.pendingScrollRatio = min(max(ratio, 0), 1)
            }
        }

        let workItem = DispatchWorkItem { [weak self] in self?.renderNow() }
        renderWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: workItem)
    }

    func scrollToSourceLine(_ line: Double) {
        guard line.isFinite, line >= 1 else { return }
        webView.evaluateJavaScript("window.syncPreviewToLine && window.syncPreviewToLine(\(line))")
    }

    func applyTemporaryHighlight(_ range: NSRange?) {
        guard let range, range.length > 0 else { clearTemporaryHighlight(); return }
        let nsText = plainText as NSString
        let safeRange = MarkdownSelectionMapper.clampedRange(range, length: nsText.length)
        guard safeRange.length > 0 else { clearTemporaryHighlight(); return }
        let text = nsText.substring(with: safeRange).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: ["text": text, "ratio": Double(safeRange.location) / Double(max(nsText.length, 1))]),
              let json = String(data: data, encoding: .utf8)
        else { return }
        webView.evaluateJavaScript("window.highlightMarkdownText && window.highlightMarkdownText(\(json).text, \(json).ratio)")
    }

    func clearTemporaryHighlight() {
        webView.evaluateJavaScript("window.clearMarkdownHighlight && window.clearMarkdownHighlight()")
    }

    private func renderNow() {
        let html = MarkdownHTMLDocumentBuilder.build(
            markdown: markdown,
            preferences: preferences,
            interactive: true,
            useLocalAssets: LocalAssetSchemeHandler.hasBundledAssets
        )
        webView.loadHTMLString(html, baseURL: LocalAssetSchemeHandler.documentBaseURL)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "selection":
            guard let payload = message.body as? [String: Any],
                  let text = payload["text"] as? String,
                  !text.isEmpty
            else {
                onSelectionChange?(NSRange(location: 0, length: 0))
                return
            }
            let ratio = payload["ratio"] as? Double ?? 0
            if let range = nearestRange(of: text, in: plainText, ratio: ratio) {
                onSelectionChange?(range)
            }
        case "task":
            guard let payload = message.body as? [String: Any],
                  let index = payload["index"] as? NSNumber,
                  let checked = payload["checked"] as? NSNumber
            else { return }
            onTaskToggle?(index.intValue, checked.boolValue)
        case "scrollSync":
            guard let payload = message.body as? [String: Any],
                  let line = payload["line"] as? Double,
                  line.isFinite
            else { return }
            onScrollLineChange?(line)
        case "ready":
            let ratio = pendingScrollRatio
            webView.evaluateJavaScript("window.restoreMarkdownScroll && window.restoreMarkdownScroll(\(ratio))")
        default:
            break
        }
    }

    private func nearestRange(of candidate: String, in text: String, ratio: Double) -> NSRange? {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let nsText = text as NSString
        var ranges: [NSRange] = []
        var search = NSRange(location: 0, length: nsText.length)
        while search.length > 0 {
            let range = nsText.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive], range: search)
            guard range.location != NSNotFound else { break }
            ranges.append(range)
            let next = range.location + max(range.length, 1)
            search = NSRange(location: next, length: max(nsText.length - next, 0))
        }
        let target = Double(nsText.length) * min(max(ratio, 0), 1)
        return ranges.min { abs(Double($0.location) - target) < abs(Double($1.location) - target) }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard navigationAction.navigationType == .linkActivated,
              let url = navigationAction.request.url
        else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""

        if scheme == "wikilink" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let target = components.queryItems?.first(where: { $0.name == "target" })?.value,
               !target.isEmpty {
                onWikiLinkClick?(target)
            }
            decisionHandler(.cancel)
            return
        }

        if isSameDocumentFragmentLink(url, currentURL: webView.url) {
            decisionHandler(.allow)
            return
        }

        if scheme == LocalAssetSchemeHandler.scheme,
           let localURL = assetSchemeHandler.resolveLocalFileURL(for: url),
           FileManager.default.fileExists(atPath: localURL.path) {
            NSWorkspace.shared.open(localURL)
            decisionHandler(.cancel)
            return
        }

        if ["https", "http", "mailto", "file"].contains(scheme) {
            NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    private func isSameDocumentFragmentLink(_ targetURL: URL, currentURL: URL?) -> Bool {
        guard targetURL.fragment != nil else { return false }
        let targetScheme = targetURL.scheme?.lowercased() ?? ""
        if targetScheme == "about" {
            return true
        }
        guard let currentURL else { return false }
        var targetComponents = URLComponents(url: targetURL, resolvingAgainstBaseURL: true)
        targetComponents?.fragment = nil
        var currentComponents = URLComponents(url: currentURL, resolvingAgainstBaseURL: true)
        currentComponents?.fragment = nil
        return targetComponents?.string == currentComponents?.string
    }
}

private final class PreviewScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: MarkdownPreviewScrollView?

    init(target: MarkdownPreviewScrollView) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
