import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../theme/app_theme.dart';

typedef RouteMapWidgetBuilder = Widget Function(
  BuildContext context,
  String embedUrl,
  List<String> routeStates,
);

/// Builds the Google Maps Embed URL matching `website/src/pages/RoutePlanner.jsx`.
String buildGoogleMapsEmbedUrl(List<String> routeStates) {
  if (routeStates.isEmpty) {
    return 'https://maps.google.com/maps?q=India&t=m&hl=en&output=embed';
  }
  if (routeStates.length == 1) {
    final single = Uri.encodeComponent('${routeStates.first}, India');
    return 'https://maps.google.com/maps?q=$single&t=m&hl=en&output=embed';
  }
  final origin = Uri.encodeComponent('${routeStates.first}, India');
  final destinations = routeStates
      .skip(1)
      .map((state) => Uri.encodeComponent('$state, India'))
      .join('+to:');
  return 'https://maps.google.com/maps?saddr=$origin&daddr=$destinations&t=m&hl=en&output=embed';
}

/// Wraps the Google Maps embed URL in an HTML `<iframe>` so Google Maps Embed
/// renders inside Android WebView instead of rejecting direct top-level loads.
String buildGoogleMapsIframeHtml(List<String> routeStates) {
  final embedUrl = buildGoogleMapsEmbedUrl(routeStates);
  final safeSrc = embedUrl
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    overflow: hidden;
    background: #F8FAFC;
  }
  iframe {
    width: 100%;
    height: 100%;
    border: 0;
    display: block;
  }
</style>
</head>
<body>
  <iframe
    title="Google Maps Interstate Corridor"
    src="$safeSrc"
    allowfullscreen
    loading="lazy"
    referrerpolicy="no-referrer-when-downgrade">
  </iframe>
</body>
</html>''';
}

/// Interactive Google Maps corridor widget for Android Route Planner.
class RouteCorridorMap extends StatefulWidget {
  final List<String> routeStates;
  final RouteMapWidgetBuilder? customMapBuilder;

  const RouteCorridorMap({
    super.key,
    required this.routeStates,
    this.customMapBuilder,
  });

  @override
  State<RouteCorridorMap> createState() => _RouteCorridorMapState();
}

class _RouteCorridorMapState extends State<RouteCorridorMap> {
  WebViewController? _controller;
  bool _mapLoading = true;
  String? _mapError;

  String get _embedUrl => buildGoogleMapsEmbedUrl(widget.routeStates);

  bool get _hasWebViewPlatform => WebViewPlatform.instance != null;

  @override
  void initState() {
    super.initState();
    _initControllerIfSupported();
  }

  @override
  void didUpdateWidget(covariant RouteCorridorMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldUrl = buildGoogleMapsEmbedUrl(oldWidget.routeStates);
    final newUrl = _embedUrl;
    if (oldUrl != newUrl) {
      if (_controller != null) {
        setState(() {
          _mapLoading = true;
          _mapError = null;
        });
        _controller!.loadHtmlString(
          buildGoogleMapsIframeHtml(widget.routeStates),
          baseUrl: 'https://maps.google.com/',
        );
      } else {
        _initControllerIfSupported();
      }
    }
  }

  void _initControllerIfSupported() {
    if (widget.customMapBuilder != null || !_hasWebViewPlatform) {
      _mapLoading = false;
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _mapLoading = true;
              _mapError = null;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() {
              _mapLoading = false;
            });
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == false) return;
            if (!mounted) return;
            setState(() {
              _mapLoading = false;
              _mapError = error.description.isNotEmpty
                  ? 'Map failed to load: ${error.description}'
                  : 'Unable to load Google Maps corridor view.';
            });
          },
        ),
      )
      ..loadHtmlString(
        buildGoogleMapsIframeHtml(widget.routeStates),
        baseUrl: 'https://maps.google.com/',
      );

    _controller = controller;
    _mapLoading = true;
    _mapError = null;
  }

  void _reloadMap() {
    if (_controller == null) {
      _initControllerIfSupported();
      setState(() {});
      return;
    }
    setState(() {
      _mapLoading = true;
      _mapError = null;
    });
    _controller!.loadHtmlString(
      buildGoogleMapsIframeHtml(widget.routeStates),
      baseUrl: 'https://maps.google.com/',
    );
  }

  @override
  Widget build(BuildContext context) {
    final routeSummary = widget.routeStates.join(' → ');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceSubtle,
              border: Border(
                bottom: BorderSide(color: AppTheme.borderColor),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.map,
                  size: 16,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Google Maps Corridor',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        routeSummary,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _reloadMap,
                  tooltip: 'Reload Map',
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(
                    LucideIcons.refreshCw,
                    size: 15,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 300,
            child: _buildMapBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildMapBody() {
    if (widget.customMapBuilder != null) {
      return widget.customMapBuilder!(context, _embedUrl, widget.routeStates);
    }

    if (!_hasWebViewPlatform || _controller == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Interactive Google Maps WebView is unavailable in this host environment.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
        ),
      );
    }

    if (_mapError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.wifiOff,
                size: 32,
                color: AppTheme.statusYellow,
              ),
              const SizedBox(height: 10),
              Text(
                _mapError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _reloadMap,
                icon: const Icon(LucideIcons.refreshCw, size: 14),
                label: const Text('Retry Map'),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        WebViewWidget(
          key: ValueKey(_embedUrl),
          controller: _controller!,
          gestureRecognizers: {
            Factory<OneSequenceGestureRecognizer>(
              () => EagerGestureRecognizer(),
            ),
          },
        ),
        if (_mapLoading)
          Container(
            color: Colors.white.withOpacity(0.86),
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppTheme.primary),
                  SizedBox(height: 10),
                  Text(
                    'Loading Google Maps corridor...',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
