import 'dart:async';
import 'dart:convert';

import 'package:rose_ext/rose_ext.dart';

import '../../l10n.dart';
import '../../model/media_item.dart';
import 'weapi.dart';

/// 网易云接口异常（风控、超时或接口返回错误码）。
class NeteaseApiException implements Exception {
  const NeteaseApiException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}

/// 网易云歌词原始响应。
class NeteaseLyricData {
  const NeteaseLyricData({
    this.original = '',
    this.translated = '',
  });

  final String original;
  final String translated;
}

/// 网易云 MV 详情摘要。
class NeteaseMvDetail {
  const NeteaseMvDetail({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.durationSec,
  });

  final String id;
  final String title;
  final String author;
  final String coverUrl;
  final int durationSec;
}

/// 网易云音乐直连接口客户端（不走代理，不带 Cookie，见 07-media-station.md 第 4.1 节）。
class NeteaseApi {
  NeteaseApi({
    required this.net,
    required this.crypto,
    this.timeout = const Duration(seconds: 5),
  });

  final NetHost net;
  final CryptoHost crypto;
  final Duration timeout;

  static const int typeSong = 1;
  static const int typeAlbum = 10;
  static const int typePlaylist = 1000;
  static const int typeMv = 1004;

  static const Map<String, String> _baseHeaders = <String, String>{
    'Referer': 'https://music.163.com/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/117.0.0.0 Safari/537.36',
  };

  /// 搜索单曲、专辑、歌单或 MV；单曲自动用 `/api/song/detail` 补全字段。
  Future<MediaSearchPage> search(
    String keyword, {
    required int type,
    int limit = 100,
    int batch = 1,
  }) async {
    final safeBatch = batch < 1 ? 1 : batch;
    final offset = limit * (safeBatch - 1);
    final data = await _postWeapi(
      Uri.parse('https://music.163.com/weapi/search/get'),
      <String, Object?>{
        's': keyword,
        'type': type,
        'limit': limit,
        'offset': '$offset',
      },
    );

    final result = _asMap(data['result']);
    if (result == null) {
      return MediaSearchPage(
        items: const <MediaItem>[],
        totalCount: 0,
        batch: safeBatch,
        hasMore: false,
      );
    }

    if (type == typeSong) {
      final rawSongs = _asList(result['songs']);
      final total = _asInt(result['songCount']) ?? rawSongs.length;
      final ids = <String>[];
      for (var i = 0; i < rawSongs.length; i++) {
        final s = _asMap(rawSongs[i]);
        final id = s?['id']?.toString() ?? '';
        if (id.isNotEmpty) ids.add(id);
      }
      final items = ids.isEmpty ? const <MediaItem>[] : await songDetails(ids);
      return MediaSearchPage(
        items: items,
        totalCount: total,
        batch: safeBatch,
        hasMore: offset + rawSongs.length < total && rawSongs.isNotEmpty,
      );
    }

    if (type == typePlaylist) {
      final raw = _asList(result['playlists']);
      final total = _asInt(result['playlistCount']) ?? raw.length;
      final items = <MediaItem>[];
      for (var i = 0; i < raw.length; i++) {
        final m = _asMap(raw[i]);
        if (m == null) continue;
        final id = (m['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final creator = _asMap(m['creator']);
        items.add(
          MediaItem(
            source: MediaSourceId.netease,
            kind: MediaItemKind.playlist,
            mediaId: id,
            title: (m['name'] ?? '').toString(),
            author: (creator?['nickname'] ?? '').toString(),
            coverUrl: normalizeHttpsUrl((m['coverImgUrl'] ?? '').toString()),
            websiteUrl: 'https://music.163.com/#/playlist?id=$id',
            trackCount: _asInt(m['trackCount']),
          ),
        );
      }
      return MediaSearchPage(
        items: items,
        totalCount: total,
        batch: safeBatch,
        hasMore: offset + raw.length < total && raw.isNotEmpty,
      );
    }

    if (type == typeAlbum) {
      final raw = _asList(result['albums']);
      final total = _asInt(result['albumCount']) ?? raw.length;
      final items = <MediaItem>[];
      for (var i = 0; i < raw.length; i++) {
        final m = _asMap(raw[i]);
        if (m == null) continue;
        final id = (m['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final artist = _asMap(m['artist']);
        items.add(
          MediaItem(
            source: MediaSourceId.netease,
            kind: MediaItemKind.album,
            mediaId: id,
            title: (m['name'] ?? '').toString(),
            author: (artist?['name'] ?? '').toString(),
            coverUrl: normalizeHttpsUrl((m['picUrl'] ?? '').toString()),
            websiteUrl: 'https://music.163.com/#/album?id=$id',
            trackCount: _asInt(m['size']),
          ),
        );
      }
      return MediaSearchPage(
        items: items,
        totalCount: total,
        batch: safeBatch,
        hasMore: offset + raw.length < total && raw.isNotEmpty,
      );
    }

    // MV (1004)
    final raw = _asList(result['mvs']);
    final total = _asInt(result['mvCount']) ?? raw.length;
    final items = <MediaItem>[];
    for (var i = 0; i < raw.length; i++) {
      final m = _asMap(raw[i]);
      if (m == null) continue;
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final durMs = _asInt(m['duration']);
      items.add(
        MediaItem(
          source: MediaSourceId.netease,
          kind: MediaItemKind.mv,
          mediaId: id,
          title: (m['name'] ?? '').toString(),
          author: (m['artistName'] ?? '').toString(),
          coverUrl: normalizeHttpsUrl((m['cover'] ?? '').toString()),
          websiteUrl: 'https://music.163.com/#/mv?id=$id',
          durationSec: durMs != null && durMs > 0 ? (durMs / 1000).round() : null,
          isVideo: true,
        ),
      );
    }
    return MediaSearchPage(
      items: items,
      totalCount: total,
      batch: safeBatch,
      hasMore: offset + raw.length < total && raw.isNotEmpty,
    );
  }

  /// 批量获取歌曲详情（每次最多 100 个 ID）。
  Future<List<MediaItem>> songDetails(List<String> ids) async {
    if (ids.isEmpty) return const <MediaItem>[];
    final out = <MediaItem>[];
    for (var start = 0; start < ids.length; start += 100) {
      final end = start + 100 > ids.length ? ids.length : start + 100;
      final chunk = ids.sublist(start, end);
      final encodedIds = '[${chunk.join(',')}]';
      final uri = Uri.parse(
        'https://music.163.com/api/song/detail?ids=${Uri.encodeQueryComponent(encodedIds)}',
      );
      final data = await _getJson(uri);
      final songs = _asList(data['songs']);
      for (var i = 0; i < songs.length; i++) {
        final s = _asMap(songs[i]);
        if (s != null) {
          out.add(mapSongDetail(s));
        }
      }
    }
    return out;
  }

  /// 获取歌单详情与曲目。
  Future<MediaCollectionDetail> playlistDetail(String id) async {
    final uri = Uri.parse(
      'https://music.163.com/api/v6/playlist/detail?id=${Uri.encodeQueryComponent(id)}&n=100000&s=8',
    );
    final data = await _getJson(uri);
    final pl = _asMap(data['playlist']);
    if (pl == null) {
      throw NeteaseApiException(MediaStationL10n.t('歌单不存在或已删除'));
    }
    final creator = _asMap(pl['creator']);
    final plId = (pl['id'] ?? id).toString();
    final item = MediaItem(
      source: MediaSourceId.netease,
      kind: MediaItemKind.playlist,
      mediaId: plId,
      title: (pl['name'] ?? '').toString(),
      author: (creator?['nickname'] ?? '').toString(),
      coverUrl: normalizeHttpsUrl((pl['coverImgUrl'] ?? '').toString()),
      websiteUrl: 'https://music.163.com/#/playlist?id=$plId',
      trackCount: _asInt(pl['trackCount']),
    );

    final rawTracks = _asList(pl['tracks']);
    final tracks = <MediaItem>[];
    for (var i = 0; i < rawTracks.length; i++) {
      final t = _asMap(rawTracks[i]);
      if (t != null) {
        tracks.add(mapSongDetail(t));
      }
    }

    final rawTrackIds = _asList(pl['trackIds']);
    final trackIds = <String>[];
    for (var i = 0; i < rawTrackIds.length; i++) {
      final tid = _asMap(rawTrackIds[i])?['id']?.toString() ?? '';
      if (tid.isNotEmpty) trackIds.add(tid);
    }

    return MediaCollectionDetail(
      item: item,
      tracks: tracks,
      description: (pl['description'] ?? '').toString(),
      trackIds: trackIds,
    );
  }

  /// 获取专辑详情与曲目。
  Future<MediaCollectionDetail> albumDetail(String id) async {
    final data = await _postWeapi(
      Uri.parse('https://music.163.com/weapi/v1/album/$id'),
      const <String, Object?>{'csrf_token': ''},
    );
    final album = _asMap(data['album']);
    if (album == null) {
      throw NeteaseApiException(MediaStationL10n.t('专辑不存在或已删除'));
    }
    final artist = _asMap(album['artist']);
    final albumId = (album['id'] ?? id).toString();
    final item = MediaItem(
      source: MediaSourceId.netease,
      kind: MediaItemKind.album,
      mediaId: albumId,
      title: (album['name'] ?? '').toString(),
      author: (artist?['name'] ?? '').toString(),
      coverUrl: normalizeHttpsUrl((album['picUrl'] ?? '').toString()),
      websiteUrl: 'https://music.163.com/#/album?id=$albumId',
      trackCount: _asInt(album['size']),
    );

    final rawSongs = _asList(data['songs']);
    final tracks = <MediaItem>[];
    for (var i = 0; i < rawSongs.length; i++) {
      final s = _asMap(rawSongs[i]);
      if (s != null) {
        tracks.add(mapSongDetail(s));
      }
    }

    return MediaCollectionDetail(
      item: item,
      tracks: tracks,
      description: (album['description'] ?? '').toString(),
    );
  }

  /// 获取 MV 播放地址。
  Future<String> mvUrl(String id) async {
    final data = await _postWeapi(
      Uri.parse('https://music.163.com/weapi/song/enhance/play/mv/url'),
      <String, Object?>{
        'id': int.tryParse(id) ?? id,
        'r': 1080,
        'csrf_token': '',
      },
    );
    final inner = _asMap(data['data']);
    final url = (inner?['url'] ?? '').toString().trim();
    if (url.isEmpty) {
      throw NeteaseApiException(MediaStationL10n.t('获取 MV 播放地址失败'));
    }
    return url;
  }

  /// 获取 MV 详情（用于补全搜索结果缺失的时长等字段）。
  Future<NeteaseMvDetail> mvDetail(String id) async {
    final data = await _postWeapi(
      Uri.parse('https://music.163.com/weapi/v1/mv/detail'),
      <String, Object?>{'id': int.tryParse(id) ?? id},
    );
    final inner = _asMap(data['data']);
    if (inner == null) {
      throw NeteaseApiException(MediaStationL10n.t('获取 MV 详情失败'));
    }
    final durMs = _asInt(inner['duration']) ?? 0;
    return NeteaseMvDetail(
      id: (inner['id'] ?? id).toString(),
      title: (inner['name'] ?? '').toString(),
      author: (inner['artistName'] ?? '').toString(),
      coverUrl: normalizeHttpsUrl((inner['cover'] ?? '').toString()),
      durationSec: durMs > 0 ? (durMs / 1000).round() : 0,
    );
  }

  /// 获取单曲原文与翻译歌词。
  Future<NeteaseLyricData> lyric(String id) async {
    final uri = Uri.parse(
      'https://music.163.com/api/song/lyric?id=${Uri.encodeQueryComponent(id)}&tv=-1&lv=-1&kv=-1&rv=-1',
    );
    final data = await _getJson(uri);
    final lrc = _asMap(data['lrc']);
    final tlyric = _asMap(data['tlyric']);
    return NeteaseLyricData(
      original: (lrc?['lyric'] ?? '').toString(),
      translated: (tlyric?['lyric'] ?? '').toString(),
    );
  }

  /// 将 `/api/song/detail` 或歌单/专辑内单曲 JSON 映射为 [MediaItem]。
  static MediaItem mapSongDetail(Map<String, Object?> song) {
    final id = (song['id'] ?? '').toString();
    final name = (song['name'] ?? '').toString();

    final transNames = _asList(song['transNames']);
    final tns = _asList(song['tns']);
    final alias = _asList(song['alias']);
    final alia = _asList(song['alia']);
    var subtitle = '';
    if (transNames.isNotEmpty) {
      subtitle = transNames.first.toString();
    } else if (tns.isNotEmpty) {
      subtitle = tns.first.toString();
    } else if (alias.isNotEmpty) {
      subtitle = alias.first.toString();
    } else if (alia.isNotEmpty) {
      subtitle = alia.first.toString();
    }

    final album = _asMap(song['album']) ?? _asMap(song['al']);
    final rawCover = (album?['picUrl'] ?? album?['blurPicUrl'] ?? '').toString();

    final artists = _asList(song['artists']);
    final ar = _asList(song['ar']);
    final artistList = artists.isNotEmpty ? artists : ar;
    var author = '';
    if (artistList.isNotEmpty) {
      final firstArtist = _asMap(artistList.first);
      author = (firstArtist?['name'] ?? '').toString();
    }

    final durMs = _asInt(song['duration']) ?? _asInt(song['dt']) ?? 0;
    final fee = _asInt(song['fee']) ?? 0;
    final noCopyright = song['noCopyrightRcmd'] != null;

    return MediaItem(
      source: MediaSourceId.netease,
      kind: MediaItemKind.song,
      mediaId: id,
      title: name,
      subtitle: subtitle,
      author: author,
      coverUrl: normalizeHttpsUrl(rawCover),
      websiteUrl: 'https://music.163.com/#/song?id=$id',
      durationSec: durMs > 0 ? (durMs / 1000).round() : 0,
      fee: fee,
      noCopyright: noCopyright,
    );
  }

  Future<Map<String, Object?>> _getJson(Uri uri) {
    return _withTimeoutRetry(() async {
      final resp = await net.get(
        uri,
        headers: _baseHeaders,
        type: NetResponseType.text,
        timeout: timeout,
      );
      return _decodeAndCheck(resp);
    });
  }

  Future<Map<String, Object?>> _postWeapi(
    Uri uri,
    Map<String, Object?> payload,
  ) async {
    final encrypted = await NeteaseWeapi.encrypt(payload, crypto);
    final body = NeteaseWeapi.encodeFormBody(encrypted);
    final headers = <String, String>{
      'Referer': _baseHeaders['Referer']!,
      'User-Agent': _baseHeaders['User-Agent']!,
      'Content-Type': 'application/x-www-form-urlencoded',
    };
    return _withTimeoutRetry(() async {
      final resp = await net.post(
        uri,
        headers: headers,
        body: body,
        type: NetResponseType.text,
        timeout: timeout,
      );
      return _decodeAndCheck(resp);
    });
  }

  Future<T> _withTimeoutRetry<T>(Future<T> Function() action) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await action();
      } catch (e) {
        if (e is TimeoutException) {
          if (attempt == 1) {
            throw NeteaseApiException(MediaStationL10n.t('网易云请求超时，请稍后重试'));
          }
          continue;
        }
        rethrow;
      }
    }
    throw NeteaseApiException(MediaStationL10n.t('网易云请求超时，请稍后重试'));
  }

  Map<String, Object?> _decodeAndCheck(NetResponse resp) {
    Map<String, Object?>? map;
    if (resp.text.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(resp.text);
        map = _asMap(decoded);
      } catch (_) {}
    }

    final code = _asInt(map?['code']);
    if (code == -462 || code == -460 || code == 460) {
      throw NeteaseApiException(
        MediaStationL10n.t('网易云风控校验，请稍后重试'),
        code: code,
      );
    }

    if (resp.status < 200 || resp.status >= 300) {
      throw NeteaseApiException(
        MediaStationL10n.trf(
          '网易云请求失败（HTTP {status}）',
          <String, String>{'status': '${resp.status}'},
        ),
        code: resp.status,
      );
    }

    if (map == null) {
      throw NeteaseApiException(MediaStationL10n.t('网易云响应格式异常'));
    }

    if (code != 200) {
      final msg = (map['message'] ?? map['msg'] ?? '').toString().trim();
      throw NeteaseApiException(
        msg.isEmpty
            ? MediaStationL10n.trf(
                '网易云接口返回错误（{code}）',
                <String, String>{'code': '$code'},
              )
            : msg,
        code: code,
      );
    }
    return map;
  }

  static Map<String, Object?>? _asMap(Object? raw) {
    if (raw is! Map) return null;
    final out = <String, Object?>{};
    raw.forEach((Object? k, Object? v) {
      if (k != null) out[k.toString()] = v;
    });
    return out;
  }

  static List<Object?> _asList(Object? raw) {
    if (raw is List) return List<Object?>.from(raw);
    return const <Object?>[];
  }

  static int? _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw);
    return null;
  }
}
