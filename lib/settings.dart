import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'setup.dart';

/// 设置页：统一清缓存（保留登录）/清登录、语言、深色、语音、朗读、
/// 余额提醒阈值、关于。所有项存 SharedPreferences，立即生效。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.dark,
    required this.onToggleDark,
    this.onOpenModelConfig,
    this.onOpenConfigBackup,
  });
  final bool dark;
  final Future<void> Function() onToggleDark;
  final VoidCallback? onOpenModelConfig;
  final VoidCallback? onOpenConfigBackup;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const MethodChannel _gecko = MethodChannel('hermes/gecko');
  String _lang = 'zh';
  double _rate = 1.0;
  double _pitch = 1.0;
  bool _autoSpeak = false;
  double _threshold = 5;
  String _cacheText = '计算中…';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshCacheSize();
  }

  Future<void> _load() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _lang = p.getString('app_lang') ?? 'zh';
      _rate = p.getDouble('tts_rate') ?? 1.0;
      _pitch = p.getDouble('tts_pitch') ?? 1.0;
      _autoSpeak = p.getBool('auto_speak') ?? false;
      _threshold = p.getDouble('balance_threshold') ?? 5;
      _loaded = true;
    });
  }

  Future<void> _save(String key, Object value) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (value is String) await p.setString(key, value);
    if (value is bool) await p.setBool(key, value);
    if (value is double) await p.setDouble(key, value);
  }

  Future<List<Directory>> _cacheDirs() async {
    final List<Directory> dirs = <Directory>[
      await getTemporaryDirectory(),
      await getApplicationCacheDirectory(),
    ];
    try {
      final Directory support = await getApplicationSupportDirectory();
      await for (final FileSystemEntity e
          in support.list(recursive: true, followLinks: false)) {
        if (e is Directory) {
          final String name = e.path.split('/').last;
          if (name == 'cache2' || name == 'cache' || name == 'startupCache') {
            dirs.add(e);
          }
        }
      }
    } catch (_) {}
    return dirs;
  }

  Future<void> _refreshCacheSize() async {
    try {
      int total = 0;
      for (final Directory dir in await _cacheDirs()) {
        if (await dir.exists()) {
          await for (final FileSystemEntity e
              in dir.list(recursive: true, followLinks: false)) {
            if (e is File) {
              try {
                total += await e.length();
              } catch (_) {}
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _cacheText = total >= 1024 * 1024
            ? '${(total / 1024 / 1024).toStringAsFixed(1)} MB'
            : '${(total / 1024).toStringAsFixed(0)} KB';
      });
    } catch (_) {
      if (mounted) setState(() => _cacheText = '未知');
    }
  }

  /// 统一清 App 所有缓存：网页缓存 + 临时/缓存目录，保留登录。
  Future<void> _clearAllCache() async {
    try {
      await _gecko.invokeMethod<bool>('clearCache');
    } catch (_) {}
    for (final Directory dir in <Directory>[
      await getTemporaryDirectory(),
      await getApplicationCacheDirectory(),
    ]) {
      if (await dir.exists()) {
        await for (final FileSystemEntity e in dir.list(followLinks: false)) {
          try {
            await e.delete(recursive: true);
          } catch (_) {}
        }
      }
    }
    await _refreshCacheSize();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('缓存已清除，登录状态保留')),
      );
    }
  }

  Future<void> _clearLogin() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('清除登录状态？'),
        content: const Text('所有站点都要重新登录，确定吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _gecko.invokeMethod<bool>('clearLogin');
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('登录状态已清除')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: <Widget>[
                Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 6), child: Text('连接', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
                ListTile(
                  leading: const Icon(Icons.cloud_outlined),
                  title: const Text('连接与模型'),
                  subtitle: const Text('添加服务器：输入一台，服务器列表多一台；再输入多第二台'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ConnectionSettingsPage(),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.rocket_launch_outlined),
                  title: const Text('一键部署说明'),
                  subtitle: const Text('没有服务器时照着做'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DeployGuidePage(),
                    ),
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 6), child: Text('配置备份', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
                if (widget.onOpenConfigBackup != null)
                  ListTile(
                    leading: const Icon(Icons.cloud_upload_outlined),
                    title: const Text('备份 / 恢复配置'),
                    subtitle: const Text('密码即钥匙：同密码覆盖、新密码新建，可看服务器上有几个备份并删除'),
                    onTap: widget.onOpenConfigBackup,
                  ),
                Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 6), child: Text('外观与语言', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
                SwitchListTile(
                  title: const Text('深色模式'),
                  value: widget.dark,
                  onChanged: (_) => widget.onToggleDark(),
                ),
                ListTile(
                  title: const Text('语言（朗读/语音）'),
                  trailing: DropdownButton<String>(
                    value: _lang,
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem(value: 'zh', child: Text('中文')),
                      DropdownMenuItem(value: 'en', child: Text('English')),
                    ],
                    onChanged: (String? v) {
                      if (v == null) return;
                      setState(() => _lang = v);
                      _save('app_lang', v);
                    },
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 6), child: Text('语音与朗读', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
                SwitchListTile(
                  title: const Text('回复自动朗读'),
                  value: _autoSpeak,
                  onChanged: (bool v) {
                    setState(() => _autoSpeak = v);
                    _save('auto_speak', v);
                  },
                ),
                ListTile(
                  title: Text('朗读语速 ${_rate.toStringAsFixed(1)}x'),
                  subtitle: Slider(
                    value: _rate,
                    min: 0.5,
                    max: 2.0,
                    divisions: 15,
                    onChanged: (double v) => setState(() => _rate = v),
                    onChangeEnd: (double v) => _save('tts_rate', v),
                  ),
                ),
                ListTile(
                  title: Text('朗读音色（音调）${_pitch.toStringAsFixed(1)}'),
                  subtitle: Slider(
                    value: _pitch,
                    min: 0.5,
                    max: 2.0,
                    divisions: 15,
                    onChanged: (double v) => setState(() => _pitch = v),
                    onChangeEnd: (double v) => _save('tts_pitch', v),
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 6), child: Text('提醒', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
                ListTile(
                  title: Text(
                    '余额提醒阈值 ¥${_threshold.toStringAsFixed(0)}',
                  ),
                  subtitle: Slider(
                    value: _threshold,
                    min: 1,
                    max: 50,
                    divisions: 49,
                    onChanged: (double v) => setState(() => _threshold = v),
                    onChangeEnd: (double v) =>
                        _save('balance_threshold', v),
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 6), child: Text('存储', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))),
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined),
                  title: const Text('清除所有缓存'),
                  subtitle: Text('网页+临时缓存 $_cacheText，保留登录'),
                  onTap: _clearAllCache,
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('清除登录状态'),
                  subtitle: const Text('所有站点重新登录'),
                  onTap: _clearLogin,
                ),
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('关于'),
                  subtitle: Text('神 v3.24.0 · Hermes 集成入口'),
                ),
              ],
            ),
    );
  }
}
