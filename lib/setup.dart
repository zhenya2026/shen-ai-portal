import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 可分发版配置：服务器/网关密钥/模型服务商/API Key 全部本地保存，
/// 不上传。默认值由 main.dart 预填，用户可覆盖。

const List<String> kProviders = <String>[
  'DeepSeek',
  'OpenAI',
  '通义千问',
  '智谱 GLM',
  'Kimi',
  '自定义',
];

/// 各服务商默认接口地址（base_url），选服务商自动填充，可改；自定义手填。
const Map<String, String> kProviderBaseUrls = <String, String>{
  'DeepSeek': 'https://api.deepseek.com/v1',
  'OpenAI': 'https://api.openai.com/v1',
  '通义千问': 'https://dashscope.aliyuncs.com/compatible-mode/v1',
  '智谱 GLM': 'https://open.bigmodel.cn/api/paas/v4',
  'Kimi': 'https://api.moonshot.cn/v1',
  '自定义': '',
};

class ConnectionForm extends StatefulWidget {
  const ConnectionForm({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  State<ConnectionForm> createState() => _ConnectionFormState();
}

class _ConnectionFormState extends State<ConnectionForm> {
  final TextEditingController _server = TextEditingController();
  final TextEditingController _gatewayKey = TextEditingController();
  final TextEditingController _modelKey = TextEditingController();
  final TextEditingController _modelBaseUrl = TextEditingController();
  final TextEditingController _filesUser = TextEditingController();
  final TextEditingController _filesPass = TextEditingController();
  String _provider = 'DeepSeek';
  String _status = '';
  bool _busy = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _server.text = p.getString('base_url') ?? '';
      _gatewayKey.text = p.getString('api_key') ?? '';
      _modelKey.text = p.getString('deepseek_key') ?? '';
      _filesUser.text = p.getString('files_user') ?? '';
      _filesPass.text = p.getString('files_pass') ?? '';
      _provider = p.getString('model_provider') ?? 'DeepSeek';
      if (!kProviders.contains(_provider)) _provider = '自定义';
      _modelBaseUrl.text = p.getString('model_base_url') ??
          kProviderBaseUrls[_provider] ??
          '';
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _server.dispose();
    _gatewayKey.dispose();
    _modelKey.dispose();
    _modelBaseUrl.dispose();
    _filesUser.dispose();
    _filesPass.dispose();
    super.dispose();
  }

  String get _base {
    String s = _server.text.trim();
    if (s.isNotEmpty && !s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'http://$s';
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Future<void> _save() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setString('base_url', _base);
    await p.setString('api_key', _gatewayKey.text.trim());
    await p.setString('deepseek_key', _modelKey.text.trim());
    await p.setString('model_provider', _provider);
    await p.setString('model_base_url', _modelBaseUrl.text.trim());
    await p.setString('files_user', _filesUser.text.trim());
    await p.setString('files_pass', _filesPass.text.trim());
    await p.setBool('setup_done', true);
    // 多服务器：输入一台就在服务器列表出现一台，再输入新地址出现第二台；
    // 同地址再保存只更新。密钥单独存 server_secrets，不进配置备份。
    if (_base.isNotEmpty) {
      final Uri u = Uri.parse(_base);
      List<dynamic> list = <dynamic>[];
      try {
        list = jsonDecode(p.getString('server_list') ?? '[]') as List<dynamic>;
      } catch (_) {}
      list.removeWhere((dynamic e) =>
          e is Map && (e['base_url'] ?? '').toString() == _base);
      list.add(<String, dynamic>{
        'name': u.host,
        'host': u.host,
        'port': u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 80),
        'base_url': _base,
      });
      await p.setString('server_list', jsonEncode(list));
      Map<String, dynamic> secrets = <String, dynamic>{};
      try {
        final dynamic d = jsonDecode(p.getString('server_secrets') ?? '{}');
        if (d is Map) secrets = Map<String, dynamic>.from(d);
      } catch (_) {}
      secrets[_base] = <String, dynamic>{
        'files_user': _filesUser.text.trim(),
        'files_pass': _filesPass.text.trim(),
        'gateway_key': _gatewayKey.text.trim(),
      };
      await p.setString('server_secrets', jsonEncode(secrets));
    }
    widget.onSaved?.call();
  }

  Future<String> _getJson(Uri uri, String key) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final HttpClientRequest req =
          await client.getUrl(uri).timeout(const Duration(seconds: 20));
      if (key.trim().isNotEmpty) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${key.trim()}',
        );
      }
      final HttpClientResponse resp =
          await req.close().timeout(const Duration(seconds: 20));
      final String body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      return body;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _test() async {
    if (_base.isEmpty) {
      setState(() => _status = '先填服务器地址');
      return;
    }
    setState(() {
      _busy = true;
      _status = '测试连接中…';
    });
    try {
      await _getJson(Uri.parse('$_base/v1/models'), _gatewayKey.text);
      String extra = '';
      if (_provider == 'DeepSeek' && _modelKey.text.trim().isNotEmpty) {
        try {
          final String body = await _getJson(
            Uri.parse('https://api.deepseek.com/user/balance'),
            _modelKey.text,
          );
          final dynamic d = jsonDecode(body);
          final List<dynamic> infos = d['balance_infos'] as List<dynamic>;
          extra =
              '，DeepSeek 余额 ¥${(infos.first as Map)['total_balance']}';
        } catch (_) {
          extra = '，余额查询失败（检查 API Key）';
        }
      } else if (_provider != 'DeepSeek') {
        extra = '（$_provider 暂不支持自动查余额）';
      }
      if (mounted) setState(() => _status = '连接成功$extra');
    } catch (e) {
      if (mounted) setState(() => _status = '连接失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importPaste() async {
    final TextEditingController c = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('粘贴导入配置'),
        content: TextField(
          controller: c,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: '粘贴配置文本（JSON 或 hermes:// 开头）',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      String text = c.text.trim();
      if (text.startsWith('hermes://')) {
        text = utf8.decode(base64Url.decode(text.substring(9).trim()));
      }
      final Map<String, dynamic> m =
          jsonDecode(text) as Map<String, dynamic>;
      setState(() {
        _server.text = (m['server'] ?? m['base_url'] ?? '').toString();
        _gatewayKey.text = (m['gateway_key'] ?? m['api_key'] ?? '').toString();
        _modelKey.text = (m['model_key'] ?? m['deepseek_key'] ?? '').toString();
        _filesUser.text = (m['files_user'] ?? '').toString();
        _filesPass.text = (m['files_pass'] ?? '').toString();
        final String prov = (m['provider'] ?? 'DeepSeek').toString();
        _provider = kProviders.contains(prov) ? prov : '自定义';
        _modelBaseUrl.text =
            (m['model_base_url'] ?? kProviderBaseUrls[_provider] ?? '')
                .toString();
        _status = '已导入，点测试连接确认后保存';
      });
    } catch (_) {
      if (mounted) setState(() => _status = '导入失败：配置格式不对');
    }
  }

  Future<void> _exportCopy() async {
    final Map<String, String> m = <String, String>{
      'server': _base,
      'gateway_key': _gatewayKey.text.trim(),
      'provider': _provider,
      'model_base_url': _modelBaseUrl.text.trim(),
      'model_key': _modelKey.text.trim(),
      'files_user': _filesUser.text.trim(),
      'files_pass': _filesPass.text.trim(),
    };
    final String code =
        'hermes://${base64Url.encode(utf8.encode(jsonEncode(m)))}';
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      setState(() => _status = '配置码已复制，发给别人粘贴导入即可（含密钥，勿公开）');
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: obscure,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const Text(
          '添加 / 连接服务器',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text('保存后这台会出现在服务器列表，并设为当前；再输入另一台地址保存，列表就多一台。密钥只保存在本机。'),
        const SizedBox(height: 16),
        _field(_server, '服务器地址', hint: '如 http://1.2.3.4 或 https://你的域名'),
        _field(_gatewayKey, '网关密钥', obscure: true),
        Row(
          children: <Widget>[
            const Text('模型服务商：'),
            const SizedBox(width: 8),
            DropdownButton<String>(
              value: _provider,
              items: kProviders
                  .map(
                    (String e) =>
                        DropdownMenuItem<String>(value: e, child: Text(e)),
                  )
                  .toList(),
              onChanged: (String? v) => setState(() {
                _provider = v ?? _provider;
                // 选服务商自动填默认接口地址，可再改；自定义清空手填
                _modelBaseUrl.text = kProviderBaseUrls[_provider] ?? '';
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _field(_modelBaseUrl, '模型接口地址（base_url）',
            hint: '如 https://api.deepseek.com/v1，自定义填你的网址'),
        _field(_modelKey, '模型 API Key（查余额用）', obscure: true),
        _field(_filesUser, '文件库账号（可选）'),
        _field(_filesPass, '文件库密码（可选）', obscure: true),
        if (_status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_status),
          ),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : _test,
                child: const Text('测试连接'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  await _save();
                  if (mounted) setState(() => _status = '已保存');
                },
                child: const Text('保存'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                onPressed: _importPaste,
                child: const Text('粘贴导入配置'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: _exportCopy,
                child: const Text('复制我的配置码'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const DeployGuidePage()),
          ),
          child: const Text('没有服务器？一键部署说明'),
        ),
      ],
    );
  }
}

class SetupWizardPage extends StatelessWidget {
  const SetupWizardPage({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('欢迎使用「神」')),
      body: ConnectionForm(onSaved: onDone),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
          onPressed: () async {
            final SharedPreferences p = await SharedPreferences.getInstance();
            await p.setBool('setup_done', true);
            onDone();
          },
          child: const Text('完成，开始使用'),
        ),
      ),
    );
  }
}

class ConnectionSettingsPage extends StatelessWidget {
  const ConnectionSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('连接与模型')),
      body: const ConnectionForm(),
    );
  }
}

class DeployGuidePage extends StatelessWidget {
  const DeployGuidePage({super.key});

  static const String _script = '''
# 1. 买一台云服务器（腾讯云/阿里云轻量，2核4G，Ubuntu 24.04）
# 2. SSH 登录后整段粘贴执行：
curl -fsSL https://raw.githubusercontent.com/NousResearch/hermes-agent/main/scripts/install.sh | bash
# 3. 按提示填你的模型 API Key（DeepSeek 等）
# 4. 启动网关并记下地址和密钥，填回本 App
hermes gateway start
''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('一键部署说明')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const Text(
            '三步：买服务器 → 粘贴命令安装 → 把地址和密钥填回 App。\n'
            '服务器建议 2核4G 起，系统选 Ubuntu 24.04。安装脚本会引导填模型 API Key。',
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const SelectableText(
              _script,
              style: TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: _script));
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('命令已复制')));
              }
            },
            child: const Text('复制部署命令'),
          ),
        ],
      ),
    );
  }
}
