import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../services/session_service.dart';

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen>
    with WidgetsBindingObserver {
  static const String _homeUrl = 'https://solarindiamart.com/';
  static const String _siteHost = 'solarindiamart.com';
  static const MethodChannel _cookieChannel =
      MethodChannel('com.solarindiamart.app/cookies');

  final WebViewCookieManager _cookieManager = WebViewCookieManager();
  final ImagePicker _imagePicker = ImagePicker();

  WebViewController? _controller;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  double _progress = 0;
  bool _isInitializing = true;
  bool _hasError = false;
  String? _errorMessage;
  DateTime? _lastBackPressTime;

  /// JavaScript injected on every page load to:
  /// 1. Completely remove website footers (since native apps don't have footers).
  /// 2. Keep footers hidden even if injected dynamically via AJAX/SPA updates.
  /// 3. Auto-check "Remember me" on login forms for permanent login UX.
  /// 4. Smooth out mobile scrolling & tap highlights.
  static const String _appEnhancementJs = r'''
(function() {
  try {
    var styleId = 'sim-native-app-style';
    if (!document.getElementById(styleId)) {
      var style = document.createElement('style');
      style.id = styleId;
      style.type = 'text/css';
      style.innerHTML = [
        'footer, #siteFooter, .sf-footer, .footer-grid, .footer-bottom,',
        '.brand-chip-footer, [role="contentinfo"],',
        'div[id*="siteFooter" i], section[class*="sf-footer" i] {',
        '  display: none !important;',
        '  visibility: hidden !important;',
        '  height: 0 !important;',
        '  min-height: 0 !important;',
        '  max-height: 0 !important;',
        '  margin: 0 !important;',
        '  padding: 0 !important;',
        '  overflow: hidden !important;',
        '  border: 0 !important;',
        '  pointer-events: none !important;',
        '}',
        'body {',
        '  padding-bottom: 92px !important;',
        '  margin-bottom: 0 !important;',
        '  -webkit-tap-highlight-color: transparent;',
        '  overscroll-behavior-y: contain;',
        '}',
        '.mobile-bottom-nav {',
        '  background: #FFFFFF !important;',
        '  border-top: 1px solid rgba(15, 23, 42, 0.08) !important;',
        '  box-shadow: 0 -4px 18px rgba(11, 27, 58, 0.06) !important;',
        '}'
      ].join('\n');
      (document.head || document.documentElement).appendChild(style);
    }

    function adjustBottomPadding() {
      var nav = document.querySelector('.mobile-bottom-nav');
      if (nav && nav.offsetHeight > 0) {
        var needed = nav.offsetHeight + 18;
        document.body.style.setProperty('padding-bottom', needed + 'px', 'important');
      } else {
        document.body.style.setProperty('padding-bottom', '0px', 'important');
      }
    }

    function hideFooters() {
      var nodes = document.querySelectorAll(
        'footer, #siteFooter, .sf-footer, .footer-grid, .footer-bottom, [role="contentinfo"]'
      );
      for (var i = 0; i < nodes.length; i++) {
        nodes[i].style.setProperty('display', 'none', 'important');
        nodes[i].style.setProperty('height', '0', 'important');
        nodes[i].style.setProperty('padding', '0', 'important');
        nodes[i].style.setProperty('margin', '0', 'important');
      }
    }

    function enableRememberMe() {
      var boxes = document.querySelectorAll('input[type="checkbox"][name="remember"]');
      for (var i = 0; i < boxes.length; i++) {
        if (!boxes[i].dataset.simAutoChecked) {
          boxes[i].checked = true;
          boxes[i].dataset.simAutoChecked = '1';
        }
      }
    }

    hideFooters();
    adjustBottomPadding();
    enableRememberMe();

    if (!window.__simObserverAttached) {
      window.__simObserverAttached = true;
      var observer = new MutationObserver(function() {
        hideFooters();
        adjustBottomPadding();
        enableRememberMe();
      });
      if (document.body) {
        observer.observe(document.body, { childList: true, subtree: true });
      }
      window.addEventListener('resize', adjustBottomPadding);
    }
  } catch (e) {}
})();
''';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initApp();
    _connectivitySub =
        Connectivity().onConnectivityChanged.listen((results) async {
      final isOnline = results.any((r) => r != ConnectivityResult.none);
      if (isOnline && _hasError && _controller != null) {
        _reloadCurrentOrHome();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _persistCookies();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySub?.cancel();
    super.dispose();
  }

  Future<void> _initApp() async {
    try {
      await SessionService.restoreCookies(_cookieManager);
    } catch (_) {
      // Non-fatal: continue loading with native WebView cookie store.
    }

    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params);

    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setBackgroundColor(Colors.white);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _progress = progress / 100.0;
          });
          // Inject early so the footer never flickers on screen.
          if (progress >= 25) {
            controller.runJavaScript(_appEnhancementJs).ignore();
          }
        },
        onPageStarted: (url) {
          if (!mounted) return;
          setState(() {
            _hasError = false;
            _errorMessage = null;
          });
          controller.runJavaScript(_appEnhancementJs).ignore();
        },
        onPageFinished: (url) async {
          await controller.runJavaScript(_appEnhancementJs);
          if (_isLogoutUrl(url)) {
            await SessionService.clearSession(_cookieManager);
          } else {
            await _persistCookies();
          }
          if (mounted) {
            setState(() {
              _progress = 1.0;
            });
          }
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true && mounted) {
            setState(() {
              _hasError = true;
              _errorMessage = error.description;
            });
          }
        },
        onNavigationRequest: (request) async {
          final uri = Uri.tryParse(request.url);
          if (uri == null) return NavigationDecision.navigate;

          // Handle external schemes (phone, email, SMS, WhatsApp, UPI, etc.)
          final scheme = uri.scheme.toLowerCase();
          if (scheme != 'http' && scheme != 'https') {
            await _openExternal(uri);
            return NavigationDecision.prevent;
          }

          final host = uri.host.toLowerCase();
          final isInternal =
              host == _siteHost || host.endsWith('.$_siteHost');

          // Open WhatsApp links externally for better UX.
          if (host.contains('wa.me') || host.contains('api.whatsapp.com')) {
            await _openExternal(uri);
            return NavigationDecision.prevent;
          }

          // Keep internal navigation and common payment/auth gateways inside WebView.
          if (isInternal ||
              host.contains('razorpay') ||
              host.contains('paytm') ||
              host.contains('phonepe') ||
              host.contains('stripe') ||
              host.contains('cashfree') ||
              host.contains('payu') ||
              host.contains('google.com')) {
            return NavigationDecision.navigate;
          }

          // External third-party websites open in the device browser.
          await _openExternal(uri);
          return NavigationDecision.prevent;
        },
      ),
    );

    // Platform-specific tuning for speed, permanent cookies, and file uploads.
    if (controller.platform is AndroidWebViewController) {
      final androidController =
          controller.platform as AndroidWebViewController;
      await AndroidWebViewController.enableDebugging(kDebugMode);
      await androidController.setMediaPlaybackRequiresUserGesture(false);
      await androidController.setTextZoom(100);
      await androidController.setOnShowFileSelector(_onAndroidFileSelect);

      final androidCookieManager =
          _cookieManager.platform as AndroidWebViewCookieManager;
      await androidCookieManager.setAcceptThirdPartyCookies(
        androidController,
        true,
      );
    } else if (controller.platform is WebKitWebViewController) {
      final wkController = controller.platform as WebKitWebViewController;
      await wkController.setAllowsBackForwardNavigationGestures(true);
    }

    await controller.loadRequest(Uri.parse(_homeUrl));

    if (!mounted) return;
    setState(() {
      _controller = controller;
      _isInitializing = false;
    });
  }

  Future<List<String>> _onAndroidFileSelect(FileSelectorParams params) async {
    try {
      final XFile? file =
          await _imagePicker.pickImage(source: ImageSource.gallery);
      if (file != null) {
        return [Uri.file(file.path).toString()];
      }
    } catch (_) {
      // User cancelled or permission denied.
    }
    return const [];
  }

  bool _isLogoutUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('/logout') || lower.contains('action=logout');
  }

  Future<void> _persistCookies() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      final result =
          await controller.runJavaScriptReturningResult('document.cookie');
      final raw = result.toString();
      if (raw.isNotEmpty && raw != '""' && raw != 'null') {
        await SessionService.saveDocumentCookies(raw);
      }
    } catch (_) {
      // Ignore if page context is temporarily unavailable.
    }

    if (Platform.isAndroid) {
      try {
        await _cookieChannel.invokeMethod<void>('flushCookies');
      } catch (_) {
        // Ignore if channel is not available.
      }
    }
  }

  Future<void> _openExternal(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Silently ignore unlaunchable schemes.
    }
  }

  Future<void> _reloadCurrentOrHome() async {
    final controller = _controller;
    if (controller == null) return;
    setState(() {
      _hasError = false;
      _errorMessage = null;
    });
    final currentUrl = await controller.currentUrl();
    if (currentUrl == null || currentUrl.isEmpty || currentUrl == 'about:blank') {
      await controller.loadRequest(Uri.parse(_homeUrl));
    } else {
      await controller.reload();
    }
  }

  Future<void> _handleBackNavigation() async {
    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
      return;
    }

    final now = DateTime.now();
    if (_lastBackPressTime == null ||
        now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Press back again to exit Solar India Mart'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
      return;
    }

    await _persistCookies();
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          bottom: true,
          top: true,
          child: Stack(
            children: [
              if (_controller != null)
                WebViewWidget(controller: _controller!),
              if (_isInitializing) _buildLoadingOverlay(),
              if (_hasError) _buildOfflineView(),
              if (!_hasError && _progress > 0 && _progress < 1.0)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 2.5,
                    backgroundColor: Colors.transparent,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF2563EB),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    return Container(
      color: Colors.white,
      width: double.infinity,
      height: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/splash/splash_logo.png',
            width: 190,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 24),
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.6,
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineView() {
    return Container(
      color: Colors.white,
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/splash/splash_logo.png',
            width: 150,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 24),
          const Icon(
            Icons.wifi_off_rounded,
            size: 48,
            color: Color(0xFF64748B),
          ),
          const SizedBox(height: 12),
          const Text(
            'No Internet Connection',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage != null && _errorMessage!.isNotEmpty
                ? 'Please check your network and try again.\n($_errorMessage)'
                : 'Please check your mobile data or Wi-Fi and try again.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF64748B),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _reloadCurrentOrHome,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }
}
