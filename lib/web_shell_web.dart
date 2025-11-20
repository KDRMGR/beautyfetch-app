// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:ui_web' as ui; // Provides platformViewRegistry on web
import 'package:flutter/material.dart';

class _WebShellView {
  static bool registered = false;
}

Widget createWebShell(String url) {
  // Register a view type for the iframe
  const viewType = 'web-shell-iframe';
  if (!_WebShellView.registered) {
    // Register the iframe view factory using platformViewRegistry
    ui.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      final iframe = html.IFrameElement()
        ..src = url
        ..style.border = '0'
        ..allow =
            'autoplay; encrypted-media; fullscreen; picture-in-picture; microphone; camera'
        ..allowFullscreen = true
        ..setAttribute('allow',
            'autoplay; encrypted-media; fullscreen; picture-in-picture; microphone; camera')
        ..setAttribute('allowfullscreen', 'true')
        ..style.width = '100%'
        ..style.height = '100%';
      return iframe;
    });
    _WebShellView.registered = true;
  }

  return const HtmlElementView(viewType: viewType);
}