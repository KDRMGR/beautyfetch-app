import 'dart:io';
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';
import 'web_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && (Platform.isAndroid)) {
    await InAppWebViewController.setWebContentsDebuggingEnabled(true);
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo)),
      home: const WebAppShell(),
    );
  }
}

class WebAppShell extends StatefulWidget {
  const WebAppShell({super.key});

  @override
  State<WebAppShell> createState() => _WebAppShellState();
}

class _WebAppShellState extends State<WebAppShell> {
  final GlobalKey _webViewKey = GlobalKey();
  InAppWebViewController? _controller;
  late PullToRefreshController _pullToRefreshController;
  double _progress = 0;
  final WebUri _initialUrl = WebUri("https://www.beautyfetch.co/");
  bool _offline = false;
  late final Stream<ConnectivityResult> _connectivityStream;
  late final StreamSubscription<ConnectivityResult> _connectivitySub;
  bool _webRedirected = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();

    _pullToRefreshController = PullToRefreshController(
      onRefresh: () async {
        if (!mounted) return;
        if (_controller != null) {
          if (Platform.isAndroid) {
            await _controller?.reload();
          } else if (Platform.isIOS) {
            final current = await _controller?.getUrl();
            await _controller?.loadUrl(urlRequest: URLRequest(url: current ?? _initialUrl));
          }
        }
      },
    );

    _connectivityStream = Connectivity().onConnectivityChanged;
    _connectivitySub = _connectivityStream.listen((result) async {
      final hasNetwork = result != ConnectivityResult.none;
      if (!mounted) return;
      setState(() => _offline = !hasNetwork);
      if (hasNetwork) {
        if (_controller != null) {
          await _controller!.loadUrl(urlRequest: URLRequest(url: _initialUrl));
        }
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub.cancel();
    try {
      _pullToRefreshController.dispose();
    } catch (_) {}
    _controller = null;
    super.dispose();
  }

  Future<NavigationActionPolicy> _navigationDelegate(NavigationAction action) async {
    final uri = action.request.url;
    if (uri == null) return NavigationActionPolicy.ALLOW;

    final scheme = uri.scheme;
    final isHttp = scheme == 'http' || scheme == 'https';

    if (!isHttp) {
      final parsed = Uri.parse(uri.toString());
      if (await canLaunchUrl(parsed)) {
        await launchUrl(parsed, mode: LaunchMode.externalApplication);
        return NavigationActionPolicy.CANCEL;
      }
    }

    // Keep all HTTP/HTTPS navigation inside the webview (do not open Safari)
    return NavigationActionPolicy.ALLOW;
  }

  Future<bool> _onWillPop() async {
    if (_controller != null && await _controller!.canGoBack()) {
      await _controller!.goBack();
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      // Use iframe-based shell inside Flutter web
      return Scaffold(
        body: SafeArea(
          child: createWebShell(_initialUrl.toString()),
        ),
      );
    }

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _progress < 1.0
                  ? LinearProgressIndicator(value: _progress)
                  : const SizedBox.shrink(),
              Expanded(
                child: _offline
                    ? _OfflineScreen(onRetry: () async {
                        final connectivity = await Connectivity().checkConnectivity();
                        final hasNetwork = connectivity != ConnectivityResult.none;
                        if (hasNetwork) {
                          setState(() => _offline = false);
                          await _controller?.loadUrl(urlRequest: URLRequest(url: _initialUrl));
                        }
                      })
                    : Stack(
                        children: [
                          InAppWebView(
                            key: _webViewKey,
                            initialUrlRequest: URLRequest(url: _initialUrl),
                            initialSettings: InAppWebViewSettings(
                              javaScriptEnabled: true,
                              domStorageEnabled: true,
                              databaseEnabled: true,
                              mediaPlaybackRequiresUserGesture: false,
                              allowsInlineMediaPlayback: true,
                              useShouldOverrideUrlLoading: true,
                              clearCache: false,
                              cacheEnabled: true,
                              thirdPartyCookiesEnabled: true,
                              supportZoom: false,
                              useHybridComposition: true,
                              allowFileAccess: true,
                              allowContentAccess: true,
                              hardwareAcceleration: true,
                              transparentBackground: false,
                            ),
                            pullToRefreshController: _pullToRefreshController,
                            onWebViewCreated: (controller) => _controller = controller,
                            shouldOverrideUrlLoading: (controller, action) async {
                              return await _navigationDelegate(action);
                            },
                            onLoadStart: (controller, url) {
                              if (!mounted) return;
                              setState(() { _progress = 0; _isLoading = true; });
                            },
                            onLoadStop: (controller, url) async {
                              if (!mounted) return;
                              setState(() { _progress = 1.0; _isLoading = false; });
                              try {
                                await _pullToRefreshController.endRefreshing();
                              } catch (_) {}
                            },
                            onLoadError: (controller, url, code, message) async {
                              if (!mounted) return;
                              setState(() { _isLoading = false; _offline = true; });
                              try {
                                await _pullToRefreshController.endRefreshing();
                              } catch (_) {}
                            },
                            onProgressChanged: (controller, p) {
                              if (!mounted) return;
                              setState(() { _progress = p / 100; });
                            },
                          ),
                          if (_isLoading)
                            Container(
                              color: Colors.white,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Image.asset(
                                      'assets/images/beautyfetch_logo.png',
                                      width: 250,
                                      height: 100,
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) {
                                        // Fallback to text logo if image fails to load
                                        return const Column(
                                          children: [
                                            Icon(Icons.shopping_bag, size: 60, color: Color(0xFFB19CD9)),
                                            SizedBox(height: 8),
                                            Text('BeautyFetch',
                                              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFFB19CD9))
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 24),
                                    const CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFB19CD9)),
                                    ),
                                    const SizedBox(height: 16),
                                    const Text('Loading...', style: TextStyle(color: Colors.grey)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineScreen extends StatelessWidget {
  final VoidCallback onRetry;
  const _OfflineScreen({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off, size: 48),
            const SizedBox(height: 12),
            const Text('You are offline', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            const Text('Check your connection and try again.'),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
