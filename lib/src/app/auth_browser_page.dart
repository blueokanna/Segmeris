import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:segmeris/src/app/app_symbols.dart';
import 'package:segmeris/src/app/app_localizations.dart';
import 'package:segmeris/src/app/bilibili_qr_login.dart';
import 'package:segmeris/src/app/external_link.dart';
import 'package:segmeris/src/rust/api/downloader.dart';

class AuthSessionBundle {
  const AuthSessionBundle({
    required this.url,
    required this.userAgent,
    required this.referer,
    required this.origin,
    required this.cookie,
  });

  final String url;
  final String userAgent;
  final String referer;
  final String origin;
  final String cookie;
}

class AuthBrowserPage extends StatefulWidget {
  const AuthBrowserPage({
    super.key,
    required this.initialUrl,
    required this.sourceUrl,
    required this.seedContext,
  });

  /// Where the browser opens: the site's sign-in entry, because that is what
  /// a session needs and because the media page can render blank inside a
  /// WebView.
  final String initialUrl;

  /// The page the collected session will be used on. It is the referer and
  /// origin a real browser would have sent for that request, so the session
  /// is filed against it rather than against the sign-in host.
  final String sourceUrl;

  final RequestContext seedContext;

  @override
  State<AuthBrowserPage> createState() => _AuthBrowserPageState();
}

class _AuthBrowserPageState extends State<AuthBrowserPage> {
  late final TextEditingController _addressCtrl;
  InAppWebViewController? _controller;
  String _currentUrl = '';
  bool _loading = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  double _progress = 0;

  /// Why the page could not be shown, when the platform view reports one.
  /// Without this a failed load and a blank WebView look identical, which is
  /// exactly the state a user cannot act on.
  String _loadError = '';

  /// Sign in with Bilibili's own QR flow and hand the session straight back.
  ///
  /// Kept in this page as well as on the home screen because the embedded
  /// browser is a platform view: where a device fails to render it, this is
  /// the way out without leaving the dialog.
  Future<void> _qrLogin() async {
    final cookie = await showBilibiliQrLoginDialog(
      context,
      requestContext: widget.seedContext,
    );
    if (!mounted || cookie == null || cookie.isEmpty) {
      return;
    }
    final page = _currentUrl.isNotEmpty ? _currentUrl : widget.initialUrl;
    final reference = widget.sourceUrl.isNotEmpty ? widget.sourceUrl : page;
    Navigator.of(context).pop(
      AuthSessionBundle(
        url: page,
        userAgent: widget.seedContext.userAgent,
        referer: reference,
        origin: _originFromUrl(reference),
        cookie: cookie,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _addressCtrl = TextEditingController(text: widget.initialUrl);
    _currentUrl = widget.initialUrl;
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncNavigationState() async {
    final controller = _controller;
    if (controller == null) return;
    final currentUrl = (await controller.getUrl())?.toString() ?? _currentUrl;
    final canGoBack = await controller.canGoBack();
    final canGoForward = await controller.canGoForward();
    if (!mounted) return;
    setState(() {
      _currentUrl = currentUrl;
      _addressCtrl.text = currentUrl;
      _canGoBack = canGoBack;
      _canGoForward = canGoForward;
    });
  }

  Future<void> _openTypedUrl() async {
    final controller = _controller;
    if (controller == null) return;
    final text = _addressCtrl.text.trim();
    if (text.isEmpty) return;
    final normalized = text.startsWith('http://') || text.startsWith('https://')
        ? text
        : 'https://$text';
    await controller.loadUrl(urlRequest: URLRequest(url: WebUri(normalized)));
  }

  /// Current page, or what the user is about to navigate to.
  String get _targetUrl =>
      _currentUrl.isNotEmpty ? _currentUrl : _addressCtrl.text.trim();

  Future<void> _openInSystemBrowser() async {
    final l = AppLocalizations.of(context);
    final target = _targetUrl;
    if (target.isEmpty) {
      return;
    }
    final launched = await openInSystemBrowser(target);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          launched
              ? l.text('auth_browser_link_copied')
              : '${l.text('auth_browser_copy_link')}: $target',
        ),
      ),
    );
  }

  Future<void> _copyCurrentUrl() async {
    final l = AppLocalizations.of(context);
    final copied = await copyLink(_targetUrl);
    if (!mounted || !copied) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l.text('auth_browser_link_copied'))));
  }

  Future<void> _importSession() async {
    final l = AppLocalizations.of(context);
    final controller = _controller;
    final activeUrl = _currentUrl.isNotEmpty ? _currentUrl : widget.initialUrl;
    if (controller == null || activeUrl.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.text('auth_browser_no_session'))),
      );
      return;
    }

    final cookieManager = CookieManager.instance();
    final cookiesByName = <String, Cookie>{};
    // The sign-in host issues the session, the media host consumes it; both
    // are asked so a cookie scoped to one of them is never missed.
    for (final candidateUrl in {
      widget.initialUrl,
      activeUrl,
      widget.sourceUrl,
    }) {
      if (candidateUrl.isEmpty) continue;
      final uri = Uri.tryParse(candidateUrl);
      if (uri == null || !uri.hasScheme) continue;
      final cookies = await cookieManager.getCookies(url: WebUri(candidateUrl));
      for (final cookie in cookies) {
        cookiesByName[cookie.name] = cookie;
      }
    }

    final cookieHeader = cookiesByName.values
        .map((cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
    final rawUserAgent = await controller.evaluateJavascript(
      source: 'window.navigator.userAgent',
    );
    final userAgent = _normalizeJsValue(rawUserAgent);
    final refererUrl = (await controller.getUrl())?.toString() ?? activeUrl;
    final reference = widget.sourceUrl.isNotEmpty
        ? widget.sourceUrl
        : refererUrl;
    final origin = _originFromUrl(reference);

    if (!mounted) return;
    if (cookieHeader.isEmpty && userAgent.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.text('auth_browser_no_session'))),
      );
      return;
    }

    Navigator.of(context).pop(
      AuthSessionBundle(
        url: refererUrl,
        userAgent: userAgent,
        referer: reference,
        origin: origin,
        cookie: cookieHeader,
      ),
    );
  }

  String _normalizeJsValue(dynamic value) {
    if (value == null) return '';
    final text = value.toString().trim();
    if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
      return text.substring(1, text.length - 1);
    }
    return text;
  }

  String _originFromUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '';
    return uri.origin;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.text('auth_browser_title')),
        actions: [
          IconButton(
            tooltip: l.text('qr_login_title'),
            onPressed: _qrLogin,
            icon: const Icon(AppSymbols.qrCode2),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _loading
              ? LinearProgressIndicator(
                  value: _progress > 0 && _progress < 1 ? _progress : null,
                )
              : const SizedBox(height: 3),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.text('auth_browser_hint'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _addressCtrl,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        onSubmitted: (_) => _openTypedUrl(),
                        decoration: InputDecoration(
                          labelText: l.text('auth_browser_address'),
                          prefixIcon: const Icon(AppSymbols.language),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _openTypedUrl,
                      icon: const Icon(AppSymbols.arrowForward),
                      label: Text(l.text('auth_browser_go')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  onPressed: _canGoBack ? () => _controller?.goBack() : null,
                  icon: const Icon(AppSymbols.arrowBack),
                ),
                IconButton(
                  onPressed: _canGoForward
                      ? () => _controller?.goForward()
                      : null,
                  icon: const Icon(AppSymbols.arrowForward),
                ),
                IconButton(
                  onPressed: () => _controller?.reload(),
                  icon: const Icon(AppSymbols.refresh),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _currentUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l.text('auth_browser_open_external'),
                  onPressed: _openInSystemBrowser,
                  icon: const Icon(AppSymbols.openInNew),
                ),
                IconButton(
                  tooltip: l.text('auth_browser_copy_link'),
                  onPressed: _copyCurrentUrl,
                  icon: const Icon(AppSymbols.link),
                ),
              ],
            ),
          ),
          if (_loadError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${l.text('auth_browser_load_failed')}: $_loadError',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.text('auth_browser_qr_fallback'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(widget.initialUrl)),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                allowsBackForwardNavigationGestures: true,
                thirdPartyCookiesEnabled: true,
                // The default hybrid-composition surface is a platform view;
                // on some Android devices it composites to a solid rectangle,
                // which is the blank page with no error to report. The
                // texture-based surface paints reliably, and the system
                // browser action stays available either way.
                useHybridComposition: false,
                // Defense in depth: never let any page (or a redirect from a
                // page) reach local files or content providers.
                allowFileAccess: false,
                allowContentAccess: false,
                allowFileAccessFromFileURLs: false,
                allowUniversalAccessFromFileURLs: false,
                userAgent: widget.seedContext.userAgent.isEmpty
                    ? null
                    : widget.seedContext.userAgent,
              ),
              onWebViewCreated: (controller) {
                _controller = controller;
              },
              // Only http/https (and the harmless about:blank) may be
              // loaded. Untrusted pages must not be able to navigate to
              // file:, content:, intent:, javascript: or data: URLs, which
              // would otherwise expose local resources to the page.
              shouldOverrideUrlLoading: (controller, navigationAction) async {
                final url = navigationAction.request.url;
                if (url == null) {
                  return NavigationActionPolicy.ALLOW;
                }
                final scheme = url.scheme.toLowerCase();
                if (scheme == 'http' ||
                    scheme == 'https' ||
                    scheme == 'about') {
                  return NavigationActionPolicy.ALLOW;
                }
                return NavigationActionPolicy.CANCEL;
              },
              onLoadStart: (controller, url) {
                if (!mounted) return;
                setState(() {
                  _loading = true;
                  _currentUrl = url?.toString() ?? _currentUrl;
                });
              },
              onLoadStop: (controller, url) async {
                if (!mounted) return;
                setState(() {
                  _loading = false;
                  _currentUrl = url?.toString() ?? _currentUrl;
                  _progress = 1;
                  _loadError = '';
                });
                await _syncNavigationState();
              },
              onReceivedError: (controller, request, error) {
                if (!mounted) return;
                // Only main-frame failures blank the page; sub-resource errors
                // are the site's business, not the user's.
                if (request.isForMainFrame != true) return;
                setState(() {
                  _loading = false;
                  _loadError = '${error.description} (${request.url})';
                });
              },
              onReceivedHttpError: (controller, request, response) {
                if (!mounted || request.isForMainFrame != true) return;
                final status = response.statusCode;
                if (status == null || status < 400) return;
                setState(() {
                  _loading = false;
                  _loadError = 'HTTP $status (${request.url})';
                });
              },
              onProgressChanged: (controller, progress) {
                if (!mounted) return;
                setState(() {
                  _progress = progress / 100;
                  _loading = progress < 100;
                });
              },
              onUpdateVisitedHistory: (controller, url, _) async {
                if (!mounted) return;
                setState(() {
                  _currentUrl = url?.toString() ?? _currentUrl;
                });
                await _syncNavigationState();
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text(
                        MaterialLocalizations.of(context).cancelButtonLabel,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _importSession,
                      icon: const Icon(AppSymbols.verifiedUser),
                      label: Text(l.text('auth_browser_import')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
