import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 配置备份：不用账号，密码即钥匙。
/// 上传时输入密码，服务器按密码哈希存一份；同密码覆盖、新密码新建；
/// 恢复时输入哪个密码就下载哪份。密码不明文上服务器：本地用
/// SHA-256（带固定域分隔前缀）算出备份 ID，只把 ID 发给服务器。
/// 备份只含白名单配置，密钥类（api_key 等）绝不进备份；
/// 文件库文件本就在服务器上，不用备份。
class ConfigBackupPage extends StatefulWidget {
  const ConfigBackupPage({
    super.key,
    required this.serverRoot,
    required this.authHeader,
  });

  /// 服务器根地址，如 http://host（无尾斜杠）。
  final String serverRoot;

  /// 文件库同款 Basic 鉴权头。
  final String authHeader;

  @override
  State<ConfigBackupPage> createState() => _ConfigBackupPageState();
}

class _ConfigBackupPageState extends State<ConfigBackupPage> {
  // 白名单：只有这些键进备份。严禁加入 api_key / deepseek_key /
  // files_pass / files_user / base_url / pending_jobs / setup_done /
  // balance_warned_date。
  static const List<String> _stringKeys = <String>[
    'portal_custom_sites',
    'portal_builtin_overrides',
    'portal_order',
    'portal_groups',
    'portal_icon_overrides',
    'portal_hidden_builtin_sites',
    'server_list',
    'app_lang',
    'model',
    'model_provider',
  ];
  static const List<String> _boolKeys = <String>['dark_mode', 'auto_speak'];
  static const List<String> _doubleKeys = <String>[
    'tts_rate',
    'tts_pitch',
    'balance_threshold',
  ];
  static const List<String> _stringListKeys = <String>['quick_commands'];

  bool _busy = false;
  String _status = '';
  int? _count;
  List<Map<String, dynamic>> _items = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    unawaited(_refreshList(silent: true));
  }

  static String _backupId(String password) =>
      sha256.convert(utf8.encode('shen-config-backup-v1:$password')).toString();

  Uri _uri(String path) =>
      Uri.parse('${widget.serverRoot.replaceAll(RegExp(r'/+$'), '')}$path');

  /// 返回 (HTTP 状态码, 解码后的 JSON 或 null)。
  Future<(int, dynamic)> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client
          .openUrl(method, _uri(path))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader, widget.authHeader);
      if (body != null) {
        final List<int> bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.headers.contentLength = bytes.length;
        request.add(bytes);
      }
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final String text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30));
      dynamic decoded;
      try {
        decoded = text.trim().isEmpty ? null : jsonDecode(text);
      } catch (_) {
        decoded = null;
      }
      return (response.statusCode, decoded);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _collect() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final Map<String, dynamic> prefs = <String, dynamic>{};
    for (final String k in _stringKeys) {
      final String? v = p.getString(k);
      if (v != null) prefs[k] = v;
    }
    for (final String k in _boolKeys) {
      final bool? v = p.getBool(k);
      if (v != null) prefs[k] = v;
    }
    for (final String k in _doubleKeys) {
      final double? v = p.getDouble(k);
      if (v != null) prefs[k] = v;
    }
    for (final String k in _stringListKeys) {
      final List<String>? v = p.getStringList(k);
      if (v != null) prefs[k] = v;
    }
    return <String, dynamic>{
      'app': 'shen',
      'version': 1,
      'created_at': DateTime.now().toIso8601String(),
      'prefs': prefs,
    };
  }

  Future<int> _apply(Map<String, dynamic> data) async {
    final dynamic raw = data['prefs'];
    if (raw is! Map) return 0;
    final Map<String, dynamic> prefs = Map<String, dynamic>.from(raw);
    final SharedPreferences p = await SharedPreferences.getInstance();
    int applied = 0;
    for (final String k in _stringKeys) {
      final dynamic v = prefs[k];
      if (v is String) {
        await p.setString(k, v);
        applied++;
      }
    }
    for (final String k in _boolKeys) {
      final dynamic v = prefs[k];
      if (v is bool) {
        await p.setBool(k, v);
        applied++;
      }
    }
    for (final String k in _doubleKeys) {
      final dynamic v = prefs[k];
      if (v is num) {
        await p.setDouble(k, v.toDouble());
        applied++;
      }
    }
    for (final String k in _stringListKeys) {
      final dynamic v = prefs[k];
      if (v is List) {
        await p.setStringList(k, v.map((dynamic e) => e.toString()).toList());
        applied++;
      }
    }
    return applied;
  }

  /// 密码输入弹窗，可显隐；[confirm] 时多一个确认框。取消返回 null。
  Future<String?> _askPassword({
    required String title,
    required String hint,
    bool confirm = false,
  }) async {
    final TextEditingController c1 = TextEditingController();
    final TextEditingController c2 = TextEditingController();
    bool obscure = true;
    String error = '';
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(hint),
              const SizedBox(height: 12),
              TextField(
                controller: c1,
                obscureText: obscure,
                autocorrect: false,
                enableSuggestions: false,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: '备份密码',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setLocal(() => obscure = !obscure),
                  ),
                ),
              ),
              if (confirm) ...<Widget>[
                const SizedBox(height: 12),
                TextField(
                  controller: c2,
                  obscureText: obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: '再输一次确认',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              if (error.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(error, style: const TextStyle(color: Color(0xFFFF3B30))),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final String pw = c1.text;
                if (pw.isEmpty) {
                  setLocal(() => error = '密码不能为空');
                  return;
                }
                if (confirm && pw != c2.text) {
                  setLocal(() => error = '两次输入不一致');
                  return;
                }
                Navigator.pop(ctx, pw);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    c1.dispose();
    c2.dispose();
    return result;
  }

  void _setStatus(String s) {
    if (mounted) setState(() => _status = s);
  }

  Future<void> _refreshList({bool silent = false}) async {
    try {
      final (int code, dynamic d) = await _request('GET', '/config-backups');
      if (!mounted) return;
      if (code == 200 && d is Map) {
        final List<Map<String, dynamic>> items = <Map<String, dynamic>>[];
        final dynamic raw = d['items'];
        if (raw is List) {
          for (final dynamic e in raw) {
            if (e is Map) items.add(Map<String, dynamic>.from(e));
          }
        }
        setState(() {
          _count = (d['count'] as num?)?.toInt() ?? items.length;
          _items = items;
        });
      } else if (!silent) {
        _setStatus('读不到备份列表（HTTP $code），服务器可能还没支持配置备份');
      }
    } catch (e) {
      if (!silent) _setStatus('连接不上服务器：$e');
    }
  }

  Future<void> _upload() async {
    final String? pw = await _askPassword(
      title: '备份到服务器',
      hint:
          '输入备份密码：和上次一样就覆盖上次的备份，换个新密码就是新建一份。'
          '密码忘了找不回，别用重要密码。',
      confirm: true,
    );
    if (pw == null || !mounted) return;
    setState(() {
      _busy = true;
      _status = '上传中…';
    });
    try {
      final Map<String, dynamic> data = await _collect();
      final (int code, dynamic d) = await _request(
        'POST',
        '/config-backup',
        <String, dynamic>{'id': _backupId(pw), 'data': data},
      );
      if (!mounted) return;
      if (code == 200 || code == 201) {
        final bool created = d is Map && d['created'] == true;
        _setStatus(created ? '已新建一份备份' : '已覆盖该密码原来的备份');
        await _refreshList(silent: true);
      } else if (code == 401) {
        _setStatus('服务器鉴权失败（文件库账号不对），先去「连接与模型」检查');
      } else {
        _setStatus('上传失败（HTTP $code）');
      }
    } catch (e) {
      _setStatus('上传失败，连接不上服务器：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final String? pw = await _askPassword(
      title: '从服务器恢复',
      hint: '输入备份时用的密码，就下载那一份配置。',
    );
    if (pw == null || !mounted) return;
    setState(() {
      _busy = true;
      _status = '下载中…';
    });
    try {
      final (int code, dynamic d) = await _request(
        'GET',
        '/config-backup?id=${_backupId(pw)}',
      );
      if (!mounted) return;
      if (code == 404) {
        _setStatus('没有找到这个密码对应的备份（密码不对，或还没用这个密码备份过）');
        return;
      }
      if (code == 401) {
        _setStatus('服务器鉴权失败（文件库账号不对），先去「连接与模型」检查');
        return;
      }
      if (code != 200 || d is! Map || d['data'] is! Map) {
        _setStatus('下载失败（HTTP $code）');
        return;
      }
      final Map<String, dynamic> data = Map<String, dynamic>.from(
        d['data'] as Map,
      );
      final dynamic prefsRaw = data['prefs'];
      final int n = prefsRaw is Map ? prefsRaw.length : 0;
      final String when = (data['created_at'] ?? '').toString();
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('恢复这份备份？'),
          content: Text(
            '备份时间：${when.isEmpty ? '未知' : when}\n共 $n 项配置，'
            '会覆盖本机现在的探索页站点、快捷指令、服务器列表、语言/深色/朗读等设置。'
            '密钥不受影响。',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('恢复'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) {
        _setStatus('已取消恢复');
        return;
      }
      final int applied = await _apply(data);
      _setStatus('已恢复 $applied 项配置，重启 App 后全部生效');
    } catch (e) {
      _setStatus('恢复失败，连接不上服务器：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteItem(Map<String, dynamic> item) async {
    final String id = (item['id'] ?? '').toString();
    if (id.isEmpty) return;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('删除这份备份？'),
        content: Text('备份 ${_shortId(id)}，删了就找不回（除非重新上传）。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final (int code, dynamic _) = await _request(
        'DELETE',
        '/config-backup?id=$id',
      );
      if (!mounted) return;
      _setStatus(
        code == 200 || code == 204
            ? '已删除备份 ${_shortId(id)}'
            : '删除失败（HTTP $code）',
      );
      await _refreshList(silent: true);
    } catch (e) {
      _setStatus('删除失败，连接不上服务器：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _shortId(String id) => id.length > 8 ? id.substring(0, 8) : id;

  static String _fmtTime(dynamic epochSeconds) {
    final int? s = (epochSeconds as num?)?.toInt();
    if (s == null || s <= 0) return '时间未知';
    final DateTime t = DateTime.fromMillisecondsSinceEpoch(s * 1000);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  static String _fmtSize(dynamic bytes) {
    final int? b = (bytes as num?)?.toInt();
    if (b == null) return '';
    if (b < 1024) return '$b B';
    return '${(b / 1024).toStringAsFixed(1)} KB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('配置备份')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const Text(
            '不用账号，密码就是钥匙：上传时输密码，同密码覆盖、新密码新建；'
            '恢复时输哪个密码就下哪份。密码忘了找不回，别用重要密码。',
          ),
          const SizedBox(height: 8),
          const Text(
            '备份含探索页站点/分组/排序、快捷指令、服务器列表、语言、深色、朗读、模型名等设置；'
            '密钥不进备份。文件库文件本就在服务器上，不用备份。',
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => unawaited(_upload()),
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('备份到服务器'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => unawaited(_restore()),
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('从服务器恢复'),
                ),
              ),
            ],
          ),
          if (_status.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(_status),
          ],
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _count == null ? '服务器备份列表' : '服务器上有 $_count 个备份',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: _busy ? null : () => unawaited(_refreshList()),
                icon: const Icon(Icons.refresh),
                tooltip: '刷新',
              ),
            ],
          ),
          if (_count != null && _items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('还没有备份，点上面「备份到服务器」传第一份。'),
            ),
          for (final Map<String, dynamic> item in _items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.archive_outlined),
              title: Text('备份 ${_shortId((item['id'] ?? '').toString())}'),
              subtitle: Text(
                '${_fmtTime(item['updated_at'])} · ${_fmtSize(item['size'])}',
              ),
              trailing: IconButton(
                onPressed: _busy ? null : () => unawaited(_deleteItem(item)),
                icon: const Icon(Icons.delete_outline),
                tooltip: '删除',
              ),
            ),
        ],
      ),
    );
  }
}
