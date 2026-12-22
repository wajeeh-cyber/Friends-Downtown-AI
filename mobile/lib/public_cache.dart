import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';

String _serverKey(String base) =>
    base64Url.encode(utf8.encode(base)).replaceAll('=', '');

/// Disk storage contains only catalogue JPEGs, never receipts or guest data.
class FoodPhotoCache {
  FoodPhotoCache({
    required this.root,
    required this.download,
    this.maxBytes = 32 * 1024 * 1024,
    this.maxPhoto = 6 * 1024 * 1024,
  });
  final Future<Directory> Function() root;
  final Future<Uint8List> Function(Uri, int) download;
  final int maxBytes, maxPhoto;
  final _pending = <String, Future<Uint8List>>{};
  Future<void> _writes = Future.value();
  static final shared = FoodPhotoCache(
    root: () async => Directory(
      '${(await getApplicationCacheDirectory()).path}/friends-food-v1',
    ),
    download: _fetch,
  );
  static Future<Uint8List> _fetch(Uri uri, int limit) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await (() async {
        final req = await client.getUrl(uri);
        req.followRedirects = false;
        final res = await req.close();
        if (res.statusCode != 200 ||
            res.contentTypeIsNotJpeg ||
            res.contentLength > limit) {
          throw const FormatException('Photo unavailable.');
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in res) {
          if (bytes.length + chunk.length > limit) {
            throw const FormatException('Photo too large.');
          }
          bytes.add(chunk);
        }
        return bytes.takeBytes();
      })().timeout(const Duration(seconds: 16));
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> get(String base, String path) {
    final m = RegExp(
      r'^/food/([0-9]+)\.jpg(?:\?v=([0-9a-z]+-[0-9a-z]+))?$',
    ).firstMatch(path);
    if (m == null || m.end != path.length) {
      return Future.error(const FormatException('Invalid photo.'));
    }
    final uri = Uri.parse(base).resolve(path);
    if (uri.scheme != 'https' &&
        !(kDebugMode && const bool.fromEnvironment('ALLOW_LOCAL_HTTP'))) {
      return Future.error(const FormatException('HTTPS required.'));
    }
    final key = '${_serverKey(base)}_${m[1]}_${m[2] ?? "unversioned"}.jpg';
    return _pending.putIfAbsent(
      key,
      () => _get(key, uri, m[2] != null).whenComplete(() {
        _pending.remove(key);
      }),
    );
  }

  Future<Uint8List> _get(String key, Uri uri, bool versioned) async {
    Directory? dir;
    if (versioned) {
      try {
        dir = await root();
        final f = File('${dir.path}/$key');
        if (await f.exists() && await f.length() <= maxPhoto) {
          final b = await f.readAsBytes();
          if (_jpeg(b)) {
            await f.setLastModified(DateTime.now());
            return b;
          }
        }
      } catch (_) {
        /* cache is optional */
      }
    }
    final bytes = await download(uri, maxPhoto);
    if (bytes.length > maxPhoto || !_jpeg(bytes)) {
      throw const FormatException('Invalid JPEG.');
    }
    final target = dir;
    if (target != null && bytes.length <= maxBytes) {
      _writes = _writes
          .then((_) async {
            await target.create(recursive: true);
            final files = <({File f, FileStat stat})>[];
            int used = 0;
            await for (final f in target.list(followLinks: false)) {
              if (f is File && f.path.endsWith('.jpg')) {
                final st = await f.stat();
                used += st.size;
                files.add((f: f, stat: st));
              }
            }
            files.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
            for (final entry in files) {
              if (used + bytes.length <= maxBytes) break;
              await entry.f.delete();
              used -= entry.stat.size;
            }
            final tmp = File('${target.path}/incoming.part');
            await tmp.writeAsBytes(bytes);
            await tmp.rename('${target.path}/$key');
          })
          .catchError((Object _) {
            /* display downloaded bytes when storage is full */
          });
      await _writes;
    }
    return bytes;
  }

  bool _jpeg(Uint8List b) =>
      b.length >= 3 && b[0] == 255 && b[1] == 216 && b[2] == 255;
}

extension on HttpClientResponse {
  bool get contentTypeIsNotJpeg =>
      headers.contentType?.mimeType != 'image/jpeg';
}

class DishPhoto extends StatefulWidget {
  final String path;
  final double height;
  const DishPhoto({super.key, required this.path, required this.height});
  @override
  State<DishPhoto> createState() => _DishPhotoState();
}

class _DishPhotoState extends State<DishPhoto> {
  late Future<Uint8List> photo = FoodPhotoCache.shared.get(
    RestaurantApi.base,
    widget.path,
  );
  @override
  void didUpdateWidget(DishPhoto old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      photo = FoodPhotoCache.shared.get(RestaurantApi.base, widget.path);
    }
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<Uint8List>(
    future: photo,
    builder: (_, s) => s.connectionState != ConnectionState.done || !s.hasData
        ? const SizedBox.shrink()
        : Image.memory(
            s.data!,
            height: widget.height,
            fit: BoxFit.cover,
            cacheWidth: 800,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
  );
}

class PublicMenuCache {
  static Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/friends-menu-${_serverKey(RestaurantApi.base)}.json',
  );
  static Future<void> save(Json data) async {
    try {
      final plain = {
        'saved': DateTime.now().toUtc().toIso8601String(),
        'products': data['products'],
        'settings': data['settings'],
      };
      final bytes = utf8.encode(jsonEncode(plain));
      if (bytes.length > 1024 * 1024) return;
      final f = await _file();
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.part');
      await tmp.writeAsBytes(bytes);
      await tmp.rename(f.path);
    } catch (_) {
      /* not required to use live menu */
    }
  }

  static Future<Json?> read() async {
    try {
      final f = await _file();
      if (!await f.exists() || await f.length() > 1024 * 1024) return null;
      final m = jsonDecode(await f.readAsString());
      return m is Json &&
              m['products'] is List &&
              m['settings'] is Map &&
              DateTime.tryParse(m['saved'] ?? '') != null
          ? m
          : null;
    } catch (_) {
      return null;
    }
  }
}
