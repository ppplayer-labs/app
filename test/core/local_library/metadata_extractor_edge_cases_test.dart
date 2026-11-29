import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:ppplayer/core/local_library/metadata_extractor.dart';
import 'package:ppplayer/core/local_library/video_probe_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ppplayer_meta_edge_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<String> writeFixture(String name, List<int> bytes) async {
    final file = File(p.join(tempDir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  group('isSupportedByMetadataGod container filter', () {
    test('allows audio and mp4/m4a containers', () {
      expect(isSupportedByMetadataGod('/tmp/song.mp3'), isTrue);
      expect(isSupportedByMetadataGod('/tmp/tone.wav'), isTrue);
      expect(isSupportedByMetadataGod('/tmp/clip.mp4'), isTrue);
      expect(isSupportedByMetadataGod('/tmp/audio.m4a'), isTrue);
      expect(isSupportedByMetadataGod('/tmp/lossless.flac'), isTrue);
      expect(isSupportedByMetadataGod('/tmp/track.ogg'), isTrue);
    });

    test('skips non-lofty video containers and extensionless paths', () {
      expect(isSupportedByMetadataGod('/tmp/test_vp9_opus.webm'), isFalse);
      expect(isSupportedByMetadataGod('/tmp/movie.mkv'), isFalse);
      expect(isSupportedByMetadataGod('/tmp/old.avi'), isFalse);
      expect(isSupportedByMetadataGod('/tmp/clip.mov'), isFalse);
      expect(isSupportedByMetadataGod('/tmp/stream.ts'), isFalse);
      expect(isSupportedByMetadataGod('/tmp/no_extension'), isFalse);
    });
  });

  group('extractMetadata edge-case resilience', () {
    test(
      'handles valid-like, corrupted, unsupported, empty, truncated, and large files',
      () async {
        final fixtures = <String, List<int>>{
          '01_valid_track.mp3': [
            0x49,
            0x44,
            0x33,
            0x03,
            0x00,
            0x00,
            0x00,
            0x00,
            0x00,
            0x00,
          ],
          '02_valid_tone.wav': [
            0x52,
            0x49,
            0x46,
            0x46,
            0x24,
            0x00,
            0x00,
            0x00,
            0x57,
            0x41,
            0x56,
            0x45,
          ],
          '03_valid_h264.mp4': [
            0x00,
            0x00,
            0x00,
            0x18,
            0x66,
            0x74,
            0x79,
            0x70,
            0x69,
            0x73,
            0x6F,
            0x6D,
          ],
          '04_vp9_opus.webm': [0x1A, 0x45, 0xDF, 0xA3, 0x01, 0x00, 0x00, 0x00],
          '05_corrupted.mp4': List<int>.filled(4096, 0xFF),
          '06_unsupported.xyz': [0xDE, 0xAD, 0xBE, 0xEF],
          '07_empty.mp4': const <int>[],
          '08_truncated.mp4': [0x00, 0x00, 0x00, 0xFF, 0x6D, 0x6F, 0x6F, 0x76],
          '09_invalid_meta.mp3': [
            0x49,
            0x44,
            0x33,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
          ],
          '10_large_meta_payload.mp3': [
            0x49,
            0x44,
            0x33,
            0x03,
            0x00,
            0x00,
            0x00,
            0x10,
            0x00,
            0x00,
            ...List<int>.filled(1024 * 1024, 0x41),
          ],
        };

        for (final entry in fixtures.entries) {
          final path = await writeFixture(entry.key, entry.value);
          final meta = await extractMetadata(path);
          expect(
            meta.title,
            isNotEmpty,
            reason: 'Title fallback for ${entry.key}',
          );
          expect(meta.artistName, isNotEmpty);
          expect(meta.albumName, isNotEmpty);
        }
      },
    );

    test('handles missing file without throwing', () async {
      final missing = p.join(tempDir.path, 'does_not_exist.mp4');
      final meta = await extractMetadata(missing);
      expect(meta.title, equals('does_not_exist'));
      expect(meta.artistName, equals('Unknown Artist'));
    });

    test(
      'handles repeated concurrent imports cleanly without deadlock',
      () async {
        final pathA = await writeFixture(
          'repeat_a.mp4',
          List<int>.filled(1024, 0x5A),
        );
        final pathB = await writeFixture(
          'repeat_b.webm',
          List<int>.filled(1024, 0xA5),
        );
        final pathC = await writeFixture('repeat_empty.mp3', const <int>[]);

        final futures = <Future<ExtractedMetadata>>[];
        for (var i = 0; i < 20; i++) {
          futures.add(extractMetadata(pathA));
          futures.add(extractMetadata(pathB));
          futures.add(extractMetadata(pathC));
        }
        final results = await Future.wait(futures);
        expect(results.length, equals(60));
        for (final meta in results) {
          expect(meta.title, isNotEmpty);
        }
      },
    );

    test(
      'VideoProbeService honours pre-cancelled CancellationToken immediately',
      () async {
        final token = CancellationToken()..cancel();
        final result = await VideoProbeService.probe(
          'file:///nonexistent/test_corrupted.mp4',
          cancellationToken: token,
        );
        expect(result, equals(VideoProbeResult.cancelled));
      },
    );
  });
}
