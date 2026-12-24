import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Image affichée par le navigateur lui-même (balise <img>) : un SVG animé
/// coûte alors presque rien, au lieu d'être décodé par Flutter.
Widget browserImage(String src, {double? height}) => SizedBox(
      height: height,
      child: IgnorePointer(
        child: HtmlElementView.fromTagName(
          tagName: 'img',
          onElementCreated: (element) {
            final img = element as web.HTMLImageElement;
            img.src = src;
            img.alt = '';
            img.style
              ..width = '100%'
              ..height = '100%'
              ..objectFit = 'contain'
              ..pointerEvents = 'none';
          },
        ),
      ),
    );
