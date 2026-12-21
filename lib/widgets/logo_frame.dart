import 'package:flutter/material.dart';

import 'remote_image.dart';

/// Shows a logo (any public https image link) in a uniform round frame:
/// centered, fully visible (never cut), with a small margin, whatever the
/// size or shape of the original picture. If the link doesn't load, [fallback]
/// is shown instead of the frame.
class LogoFrame extends StatefulWidget {
  final String url;
  final double size;
  final Widget fallback;

  const LogoFrame({super.key, required this.url, required this.size, required this.fallback});

  @override
  State<LogoFrame> createState() => _LogoFrameState();
}

class _LogoFrameState extends State<LogoFrame> {
  bool _failed = false;

  @override
  void didUpdateWidget(LogoFrame old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || widget.url.isEmpty) return widget.fallback;
    final inner = widget.size * 0.72;
    return Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x1A000000)),
      ),
      child: RemoteImage(
        url: widget.url,
        size: inner,
        fallback: SizedBox(width: inner, height: inner),
        onError: () {
          if (mounted && !_failed) setState(() => _failed = true);
        },
      ),
    );
  }
}
