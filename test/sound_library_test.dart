import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/services/sound_library.dart';

void main() {
  late Directory tmp;
  late Directory root;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('stikio_sounds_');
    root = Directory('${tmp.path}/sounds');
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<File> source(
    String name, [
    List<int> bytes = const [1, 2, 3, 4],
  ]) async {
    final f = File('${tmp.path}/$name');
    await f.writeAsBytes(bytes);
    return f;
  }

  test(
    'ajoute une copie, la garde après redémarrage, plus récent en tête',
    () async {
      final lib = SoundLibrary();
      await lib.init(root: root);
      final rec = await source('rec_123.m4a');
      final a = await lib.add(
        rec.path,
        kind: SoundKind.voice,
        durationMs: 2300,
      );
      final b = await lib.add(
        (await source('Rire du chat.MP3')).path,
        kind: SoundKind.file,
        name: 'Rire du chat',
      );

      // Le fichier d'origine (souvent temporaire) peut disparaître : la copie reste.
      await rec.delete();
      expect(lib.fileOf(a).existsSync(), isTrue);
      expect(lib.fileOf(b).path, endsWith('.mp3'));
      expect(lib.sounds.map((s) => s.name), ['Rire du chat', 'Voix 1']);

      final again = SoundLibrary();
      await again.init(root: root);
      expect(again.sounds.map((s) => s.id), [b.id, a.id]);
      expect(again.sounds.last.kind, SoundKind.voice);
      expect(again.sounds.last.durationMs, 2300);
    },
  );

  test('noms par défaut, renommage et nom tiré du fichier', () async {
    final lib = SoundLibrary();
    await lib.init(root: root);
    final f = await source('x.m4a');
    final v1 = await lib.add(f.path, kind: SoundKind.voice);
    await lib.add(f.path, kind: SoundKind.voice);
    expect(lib.nextName(SoundKind.voice), 'Voix 3');

    await lib.rename(v1, '   ');
    expect(v1.name, 'Voix 1', reason: 'un nom vide est ignoré');
    await lib.rename(v1, 'Ouais ouais');
    expect(
      lib.nextName(SoundKind.voice),
      'Voix 1',
      reason: 'le nom libéré est réutilisé',
    );
    await lib.rename(v1, 'x' * 80);
    expect(v1.name.length, SoundLibrary.maxNameLength);

    expect(
      SoundLibrary.nameFromPath('/a/b/Mon_super_son.opus'),
      'Mon super son',
    );
    expect(SoundLibrary.nameFromPath(r'C:\a\cri.wav'), 'cri');
  });

  test('suppression : ligne et fichier', () async {
    final lib = SoundLibrary();
    await lib.init(root: root);
    final s = await lib.add((await source('a.wav')).path, kind: SoundKind.fx);
    final file = lib.fileOf(s);
    await lib.remove(s);
    expect(lib.sounds, isEmpty);
    expect(file.existsSync(), isFalse);

    final again = SoundLibrary();
    await again.init(root: root);
    expect(again.sounds, isEmpty);
  });

  test('fichier disparu ou index illisible : pas de plantage', () async {
    final lib = SoundLibrary();
    await lib.init(root: root);
    final keep = await lib.add(
      (await source('a.m4a')).path,
      kind: SoundKind.voice,
    );
    final gone = await lib.add(
      (await source('b.m4a')).path,
      kind: SoundKind.voice,
    );
    await lib.fileOf(gone).delete();

    final again = SoundLibrary();
    await again.init(root: root);
    expect(again.sounds.map((s) => s.id), [keep.id]);

    await File('${root.path}/sounds.json').writeAsString('{pas du json');
    final broken = SoundLibrary();
    await broken.init(root: root);
    expect(broken.sounds, isEmpty);
  });
}
