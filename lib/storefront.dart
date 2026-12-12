import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import 'catalog.dart';

class Storefront extends StatefulWidget {
  const Storefront({
    required this.location,
    required this.onLocation,
    required this.topInset,
    super.key,
  });

  final ValueNotifier<Uri?> location;
  final ValueChanged<Uri> onLocation;
  final double topInset;

  @override
  State<Storefront> createState() => StorefrontState();
}

class StorefrontState extends State<Storefront> {
  InAppWebViewController? controller;
  Uri? failedUrl;
  int progress = 0;

  final settings = InAppWebViewSettings(
    useShouldOverrideUrlLoading: true,
    javaScriptCanOpenWindowsAutomatically: false,
    supportMultipleWindows: true,
    allowsBackForwardNavigationGestures: true,
    isInspectable: false,
    contentBlockers: [
      ContentBlocker(
        trigger: ContentBlockerTrigger(
          urlFilter:
              r'^https?://([^/]+\.)?(facebook\.com|facebook\.net|stats\.wp\.com|googletagmanager\.com|google-analytics\.com|doubleclick\.net|googleadservices\.com|tiktok\.com|hotjar\.com|clarity\.ms)([/:]|$)',
        ),
        action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
      ),
      ContentBlocker(
        trigger: ContentBlockerTrigger(
          urlFilter:
              r'^https://(www\.)?freshkicks-eg\.com/wp-content/(litespeed/js/(c58856e933a102b7bce26e11ab073cb2|8b863436ea3900ccc45a7ffef5cf7da9|6be90ba391ad9356b428c7def0cf8a3b)\.js|plugins/jetpack/jetpack_vendor/automattic/woocommerce-analytics/)',
        ),
        action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    widget.location.addListener(navigate);
  }

  @override
  void didUpdateWidget(covariant Storefront oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topInset != widget.topInset) updateHeaderInset();
  }

  void updateHeaderInset() {
    controller?.evaluateJavascript(source: headerInsetScript);
  }

  String get headerInsetScript =>
      'if (["freshkicks-eg.com", "www.freshkicks-eg.com"].includes(location.hostname)) {'
      'document.documentElement?.style.setProperty("--fk-header-inset", "${widget.topInset}px");'
      '}';

  @override
  void dispose() {
    widget.location.removeListener(navigate);
    super.dispose();
  }

  void navigate() {
    final url = widget.location.value;
    if (url == null || !isStore(url) || isAccount(url)) return;
    setState(() {
      failedUrl = null;
      progress = 0;
    });
    controller?.loadUrl(urlRequest: URLRequest(url: WebUri.uri(url)));
  }

  Future<bool> goBack() async {
    if (await controller?.canGoBack() != true) return false;
    await controller?.goBack();
    return true;
  }

  Future<void> openExternal(Uri url) async {
    if (!{'https', 'tel', 'mailto'}.contains(url.scheme)) return;
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Report unavailable handlers without interrupting the store session.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this link.')),
      );
    }
  }

  void reportLocation(WebUri? value) {
    if (value == null || !isStore(value) || isAccount(value)) return;
    widget.onLocation(value);
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.location.value ?? store;
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Colors.white)),
        Positioned.fill(
          child: InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri.uri(initial)),
            initialSettings: settings,
            initialUserScripts: UnmodifiableListView([
              UserScript(
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                forMainFrameOnly: true,
                source: "$headerInsetScript\n$guestScript",
              ),
            ]),
            onWebViewCreated: (value) => controller = value,
            shouldOverrideUrlLoading: (_, action) async {
              final url = action.request.url;
              if (url == null) return NavigationActionPolicy.CANCEL;
              if (isStore(url)) {
                return isAccount(url)
                    ? NavigationActionPolicy.CANCEL
                    : NavigationActionPolicy.ALLOW;
              }
              if (action.isForMainFrame == true) {
                await openExternal(url);
                return NavigationActionPolicy.CANCEL;
              }
              return url.scheme == 'https'
                  ? NavigationActionPolicy.ALLOW
                  : NavigationActionPolicy.CANCEL;
            },
            onCreateWindow: (_, action) async {
              final url = action.request.url;
              if (url == null || isAccount(url)) return false;
              if (isStore(url)) {
                controller?.loadUrl(urlRequest: URLRequest(url: url));
              } else {
                await openExternal(url);
              }
              return false;
            },
            onLoadStart: (view, url) {
              if (url != null && isStore(url) && isAccount(url)) {
                view.stopLoading();
                view.loadUrl(urlRequest: URLRequest(url: WebUri.uri(store)));
              }
            },
            onLoadStop: (_, url) {
              reportLocation(url);
              if (url != null && isStore(url)) updateHeaderInset();
            },
            onUpdateVisitedHistory: (_, url, _) => reportLocation(url),
            onProgressChanged: (_, value) => setState(() => progress = value),
            onReceivedError: (_, request, _) {
              if (request.isForMainFrame != false && isStore(request.url)) {
                setState(() => failedUrl = request.url);
              }
            },
            onReceivedHttpError: (_, request, error) {
              if (request.isForMainFrame != false &&
                  isStore(request.url) &&
                  (error.statusCode ?? 0) >= 400) {
                setState(() => failedUrl = request.url);
              }
            },
          ),
        ),
        if (failedUrl != null)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 40),
                    const SizedBox(height: 14),
                    const Text('The store could not load.'),
                    TextButton(
                      onPressed: () {
                        final url = failedUrl!;
                        setState(() => failedUrl = null);
                        controller?.loadUrl(
                          urlRequest: URLRequest(url: WebUri.uri(url)),
                        );
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (progress < 100)
          LinearProgressIndicator(value: progress == 0 ? null : progress / 100),
      ],
    );
  }
}

const guestScript = r'''
(() => {
  if (!['freshkicks-eg.com', 'www.freshkicks-eg.com'].includes(location.hostname)) return;
  const insert = () => {
    if (!document.documentElement || document.getElementById('fk-guest')) return;
    const style = document.createElement('style');
    style.id = 'fk-guest';
    style.textContent = 'a[href*="/my-account"], a[href*="wp-login.php"], ' +
      '#login-modal, .woocommerce-form-login-toggle, .woocommerce-form-login, .register-form, ' +
      '.woocommerce-account-fields .create-account, #customer_login, .ecomus-mobile-navigation-bar, .woocommerce-breadcrumb, .site-breadcrumb, ' +
      '.elementor-widget-ecomus-product-breadcrumb { display: none !important; }' +
      '.fk-inset-header { box-sizing: content-box !important; padding-top: var(--fk-header-inset, 0px) !important; }';
    document.documentElement.appendChild(style);
  };
  insert();
  let insetHeader;
  const fitHeader = () => {
    const bar = document.getElementById('topbar');
    const header = bar && getComputedStyle(bar).display !== 'none'
      ? bar : document.getElementById('site-header');
    if (!header || header === insetHeader) return;
    insetHeader?.classList.remove('fk-inset-header');
    header.classList.add('fk-inset-header');
    insetHeader = header;
  };
  const ready = () => {
    insert();
    fitHeader();
  };
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', ready);
  } else {
    ready();
  }
  addEventListener('resize', fitHeader);
  document.addEventListener('click', (event) => {
    const anchor = event.target.closest?.('a[href]');
    if (!anchor) return;
    const url = new URL(anchor.href, location.href);
    if (/\/(my-account|wp-login\.php|wp-signup\.php)(\/|$)/i.test(url.pathname) ||
        /^(login|register|signup)$/i.test(url.searchParams.get('mode') || '')) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);
})();
''';
