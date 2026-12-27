import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;

/// Why a logo link can't be shown (in French, readable by the admin).
class ImageLoadException implements Exception {
  final String message;
  const ImageLoadException(this.message);
  @override
  String toString() => message;
}

class LoadedImage {
  final Uint8List bytes;
  final bool isSvg;
  const LoadedImage(this.bytes, this.isSvg);
}

/// Downloads a logo from any public https link and checks it really is an
/// image (PNG, JPG, WebP, GIF, BMP or SVG). Results are cached for the
/// session, so each logo is downloaded only once.
class ImageLoader {
  static const _maxBytes = 6 * 1024 * 1024;
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/124.0 Mobile Safari/537.36';

  static final Map<String, Future<LoadedImage>> _cache = {};

  /// Logos déjà téléchargés : affichés tout de suite, sans repasser par
  /// les initiales (plus d'image qui « disparaît puis revient »).
  static final Map<String, LoadedImage> _ready = {};

  static LoadedImage? ready(String url) => _ready[url];

  /// Télécharge à l'avance (les erreurs sont ignorées).
  static void prefetch(String url) {
    if (url.isEmpty || _cache.containsKey(url)) return;
    load(url).then<void>((_) {}, onError: (Object _) {});
  }

  /// Cleans up a pasted link: adds https:// when missing and upgrades http://
  /// (Android blocks plain http). Returns '' when it can't be a link.
  static String normalize(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    if (s.startsWith('//')) s = 'https:$s';
    if (s.startsWith('http://')) s = 'https://${s.substring(7)}';
    if (!s.startsWith('https://')) s = 'https://$s';
    final uri = Uri.tryParse(s);
    return (uri != null && uri.host.contains('.')) ? s : '';
  }

  static Future<LoadedImage> load(String url) {
    final cached = _cache[url];
    if (cached != null) return cached;
    final future = _fetch(url);
    _cache[url] = future;
    // A failed download isn't kept: it can be retried later.
    future.then<void>(
      (image) => _ready[url] = image,
      onError: (Object _) {
        _cache.remove(url);
      },
    );
    return future;
  }

  /// Sites de logos qui refusent l'appli web (pas d'en-tête CORS) : passés par
  /// l'adresse de la PWA (réécritures de web/vercel.json). Sinon le logo
  /// serait affiché en HTML par-dessus le dessin Flutter, ce qui ralentit
  /// beaucoup les listes.
  static const _proxied = {
    'crests.football-data.org': 'fd',
    'www.footylogos.com': 'footy',
    'encrypted-tbn0.gstatic.com': 'tbn',
  };

  static Uri? webProxy(Uri? uri, {bool web = kIsWeb, Uri? base}) {
    if (!web || uri == null) return uri;
    final key = _proxied[uri.host];
    if (key == null) return uri;
    final origin = base ?? Uri.base;
    if (origin.host == 'localhost' || origin.host.isEmpty) return uri;
    return Uri(
      scheme: origin.scheme,
      host: origin.host,
      port: origin.port,
      path: '/logos/$key${uri.path}',
      query: uri.hasQuery ? uri.query : null,
    );
  }

  static Future<LoadedImage> _fetch(String url) async {
    final fixed = normalize(url);
    final uri = fixed.isEmpty ? null : webProxy(Uri.tryParse(fixed));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const ImageLoadException("Ce texte n'est pas un lien d'image.");
    }
    final http.Response response;
    try {
      response = await http
          .get(uri, headers: {'User-Agent': _userAgent, 'Accept': 'image/*,*/*;q=0.8'})
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const ImageLoadException('Site injoignable (vérifiez la connexion et le lien).');
    }
    final code = response.statusCode;
    if (code == 401 || code == 403) {
      throw const ImageLoadException(
        "Le site refuse l'accès à cette image (elle est protégée). Essayez une autre source.",
      );
    }
    if (code == 404 || code == 410) {
      throw const ImageLoadException('Image introuvable : le lien est cassé.');
    }
    if (code != 200) {
      throw ImageLoadException('Le site a répondu avec une erreur ($code).');
    }
    final bytes = response.bodyBytes;
    if (bytes.isEmpty) throw const ImageLoadException('Le fichier est vide.');
    if (bytes.length > _maxBytes) {
      throw const ImageLoadException('Image trop lourde (6 Mo maximum).');
    }

    // Look at the file itself, not at its name or its link.
    final head = String.fromCharCodes(bytes.take(600)).toLowerCase().trimLeft();
    if (head.startsWith('<')) {
      if (head.contains('<svg')) return LoadedImage(bytes, true);
      throw const ImageLoadException(
        "Ce lien est une page web, pas une image. Faites un clic droit sur l'image, "
        "puis « Copier l'adresse de l'image ».",
      );
    }
    bool starts(List<int> magic) {
      if (bytes.length < magic.length) return false;
      for (var i = 0; i < magic.length; i++) {
        if (bytes[i] != magic[i]) return false;
      }
      return true;
    }

    final isPng = starts([0x89, 0x50, 0x4E, 0x47]);
    final isJpeg = starts([0xFF, 0xD8]);
    final isGif = starts([0x47, 0x49, 0x46]);
    final isBmp = starts([0x42, 0x4D]);
    final isWebp =
        starts([0x52, 0x49, 0x46, 0x46]) && bytes.length > 12 && String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    if (isPng || isJpeg || isGif || isBmp || isWebp) return LoadedImage(bytes, false);
    if (bytes.length > 12 && String.fromCharCodes(bytes.sublist(4, 12)).startsWith('ftypavi')) {
      throw const ImageLoadException('Format AVIF non pris en charge. Choisissez une image PNG, JPG, WebP ou SVG.');
    }
    throw const ImageLoadException('Format non reconnu. Utilisez une image PNG, JPG, WebP, GIF ou SVG.');
  }
}

/// A network image (PNG/JPG/WebP or SVG, like most crests) that shows
/// [fallback] while loading and if it can't be loaded ([onError] is then
/// called).
class RemoteImage extends StatelessWidget {
  final String url;
  final double size;
  final Widget fallback;
  final VoidCallback? onError;

  const RemoteImage({super.key, required this.url, required this.size, required this.fallback, this.onError});

  Widget _failed() {
    final callback = onError;
    if (callback != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => callback());
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2;
    final ready = ImageLoader.ready(url);
    if (ready != null) {
      return SizedBox(width: size, height: size, child: _show(ready, pixelRatio));
    }
    return SizedBox(
      width: size,
      height: size,
      child: FutureBuilder<LoadedImage>(
        future: ImageLoader.load(url),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            // Dans la PWA, certains sites bloquent le téléchargement direct :
            // le navigateur affiche alors l'image lui-même.
            final link = ImageLoader.normalize(url);
            if (kIsWeb && link.isNotEmpty) {
              return Image.network(
                link,
                width: size,
                height: size,
                fit: BoxFit.contain,
                webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                errorBuilder: (_, _, _) => _failed(),
              );
            }
            return _failed();
          }
          final image = snapshot.data;
          if (image == null) return fallback;
          return _show(image, pixelRatio);
        },
      ),
    );
  }

  Widget _show(LoadedImage image, double pixelRatio) {
    if (image.isSvg) {
      return SvgPicture.memory(
        image.bytes,
        width: size,
        height: size,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => fallback,
        errorBuilder: (_, _, _) => _failed(),
      );
    }
    return Image.memory(
      image.bytes,
      width: size,
      height: size,
      fit: BoxFit.contain,
      cacheWidth: (size * pixelRatio).round().clamp(32, 600),
      errorBuilder: (_, _, _) => _failed(),
    );
  }
}
