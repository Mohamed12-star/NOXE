import 'package:flutter_test/flutter_test.dart';
import 'package:noxe/widgets/remote_image.dart';

void main() {
  final base = Uri.parse('https://n23-pronos.vercel.app/?ref=ABC#/');

  test('logos football-data passés par la PWA', () {
    final u = ImageLoader.webProxy(Uri.parse('https://crests.football-data.org/61.png'), web: true, base: base);
    expect(u.toString(), 'https://n23-pronos.vercel.app/logos/fd/61.png');
  });

  test('requête gardée, autres sites et Android inchangés', () {
    final g = ImageLoader.webProxy(
      Uri.parse('https://encrypted-tbn0.gstatic.com/images?q=tbn:abc'),
      web: true,
      base: base,
    );
    expect(g.toString(), 'https://n23-pronos.vercel.app/logos/tbn/images?q=tbn:abc');
    final w = Uri.parse('https://upload.wikimedia.org/a.png');
    expect(ImageLoader.webProxy(w, web: true, base: base), w);
    final fd = Uri.parse('https://crests.football-data.org/61.png');
    expect(ImageLoader.webProxy(fd, web: false, base: base), fd);
  });
}
