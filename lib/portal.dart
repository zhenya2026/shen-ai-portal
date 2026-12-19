import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show OneSequenceGestureRecognizer;
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/widgets.dart'
    show AndroidViewSurface, PlatformViewLink;

class PortalSite {
  const PortalSite(this.name, this.url, this.domain, this.color, this.glyph, {this.id});
  final String name;
  final String url;
  final String domain;
  final Color color;
  final String glyph;
  final String? id; // 自定义站点唯一 id，内置站点为 null

  String get key => id ?? url;
}

const List<PortalSite> kAiSites = <PortalSite>[
  PortalSite('ChatGPT', 'https://chatgpt.com', 'chatgpt.com', Color(0xFF10A37F), '✦'),
  PortalSite('Muse', 'https://muse.ai', 'muse.ai', Color(0xFF6D28D9), '◉'),
  PortalSite('Claude', 'https://claude.ai', 'claude.ai', Color(0xFFC15F3C), '✳'),
  PortalSite('Gemini', 'https://gemini.google.com/app', 'gemini.google.com', Color(0xFF4285F4), '✧'),
  PortalSite('Grok', 'https://grok.com', 'grok.com', Color(0xFF000000), '𝕏'),
  PortalSite('Antigravity', 'https://antigravity.google.com', 'antigravity.google.com', Color(0xFF111827), '⌁'),
  PortalSite('DeepSeek', 'https://chat.deepseek.com', 'chat.deepseek.com', Color(0xFF4D6BFE), 'D'),
  PortalSite('豆包', 'https://www.doubao.com/chat', 'doubao.com', Color(0xFFD97706), '豆'),
  PortalSite('智谱清言', 'https://chatglm.cn', 'chatglm.cn', Color(0xFF3859FF), '智'),
  PortalSite('千问', 'https://www.qianwen.com', 'qianwen.com', Color(0xFF6C3CE9), '千'),
  PortalSite('Mimo', 'https://mimo.xiaomi.com', 'mimo.xiaomi.com', Color(0xFF000000), 'M'),
  PortalSite('腾讯混元', 'https://hunyuan.tencent.com', 'hunyuan.tencent.com', Color(0xFF0052D9), '腾'),
  PortalSite('百川智能', 'https://www.baichuan-ai.com', 'baichuan-ai.com', Color(0xFFFF6A00), '百'),
  PortalSite('元宝', 'https://yuanbao.tencent.com', 'yuanbao.tencent.com', Color(0xFF07C160), '元'),
  PortalSite('Stepfun', 'https://www.stepfun.com', 'stepfun.com', Color(0xFF000000), 'S'),
  PortalSite('文心一言', 'https://yiyan.baidu.com', 'yiyan.baidu.com', Color(0xFF2932E1), '文'),
  PortalSite('Kimi', 'https://www.kimi.com', 'kimi.com', Color(0xFF000000), 'K'),
];

const List<PortalSite> kWebSites = <PortalSite>[
  PortalSite('TikTok', 'https://www.tiktok.com/foryou', 'tiktok.com', Color(0xFF000000), '♪'),
  PortalSite('YouTube', 'https://www.youtube.com', 'youtube.com', Color(0xFFCC0000), '▶'),
  PortalSite('GitHub', 'https://github.com', 'github.com', Color(0xFF24292F), 'GH'),
  PortalSite('LINUX DO', 'https://linux.do', 'linux.do', Color(0xFFD97706), 'L'),
  PortalSite('Facebook', 'https://www.facebook.com', 'facebook.com', Color(0xFF1877F2), 'f'),
];

const String _kCustomKey = 'portal_custom_sites';
const String _kOverrideKey = 'portal_builtin_overrides';
const String _kOrderKey = 'portal_order';
const String _kGroupKey = 'portal_groups';
const String _kIconKey = 'portal_icon_overrides';
const String _kHiddenBuiltinKey = 'portal_hidden_builtin_sites';
const List<String> kPortalGroups = <String>['AI 助手', '常用网站', '我的站点'];

/// 默认分组：按域名/名称关键词判组，判不出进「我的站点」。
String classifySite(PortalSite s) {
  final String h = '${s.domain} ${s.name}'.toLowerCase();
  const List<String> ai = <String>[
    'chatgpt', 'openai', 'claude', 'anthropic', 'gemini', 'grok', 'deepseek',
    'kimi', 'moonshot', 'qwen', 'tongyi', 'doubao', 'copilot', 'perplexity',
    'antigravity', 'muse.ai', 'poe.com', 'huggingface', 'midjourney',
  ];
  const List<String> common = <String>[
    'tiktok', 'youtube', 'github', 'facebook', 'twitter', 'x.com', 'bilibili',
    'zhihu', 'weibo', 'douyin', 'xiaohongshu', 'google', 'baidu', 'linux.do',
    'instagram', 'reddit', 'taobao', 'jd.com', 'amazon',
  ];
  if (ai.any(h.contains)) return 'AI 助手';
  if (common.any(h.contains)) return '常用网站';
  return '我的站点';
}

const List<Color> _kPalette = <Color>[
  Color(0xFF2563EB),
  Color(0xFF059669),
  Color(0xFFD97706),
  Color(0xFFDC2626),
  Color(0xFF7C3AED),
  Color(0xFF0891B2),
  Color(0xFFDB2777),
  Color(0xFF4D7C0F),
];

PortalSite _customSite(String id, String name, String url) {
  final String host = Uri.tryParse(url)?.host ?? url;
  final int hash = host.codeUnits.fold<int>(0, (int a, int b) => a + b);
  final String glyph = name.trim().isEmpty ? '站' : name.trim().substring(0, 1).toUpperCase();
  return PortalSite(name, url, host, _kPalette[hash % _kPalette.length], glyph, id: id);
}

/// 自动补 https，返回规范化网址；不合法返回 null。
String? _normalizeUrl(String raw) {
  String s = raw.trim();
  if (s.isEmpty) return null;
  if (!s.contains('://')) s = 'https://$s';
  final Uri? uri = Uri.tryParse(s);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) return null;
  return uri.toString();
}

class _OpenTab {
  _OpenTab(this.site, {this.parentTid});
  PortalSite site;
  int progress = 0;
  String lastTitle = '';
  String baselineTitle = ''; // 切到后台时的标题，变化=有新消息/回复
  int baselineUnread = 0;
  bool wasForegroundLoaded = false; // 曾在前台加载完，才有资格报变化
  DateTime? lastNotifyAt;
  final String? parentTid; // 登录弹窗标签的原标签 tid，关弹窗后切回
  bool get isPopup => parentTid != null;
  String get tid => site.key;
}

class PortalPage extends StatefulWidget {
  const PortalPage({
    super.key,
    required this.active,
    required this.dark,
    this.onWebModeChanged,
    this.onSelectMainTab,
    this.onDownloadSaved,
  });
  final bool active;
  final bool dark;
  final ValueChanged<bool>? onWebModeChanged;
  final ValueChanged<int>? onSelectMainTab;
  final VoidCallback? onDownloadSaved;

  @override
  State<PortalPage> createState() => _PortalPageState();
}

class _PortalPageState extends State<PortalPage> with WidgetsBindingObserver {
  final List<_OpenTab> _tabs = <_OpenTab>[];
  final List<PortalSite> _custom = <PortalSite>[];
  final Set<String> _hiddenBuiltin = <String>{}; // 已删除的内置站点 name，可从添加入口恢复
  final Map<String, String> _overrides = <String, String>{};
  List<String> _order = <String>[]; // 图标顺序（site.key），拖拽后保存
  Map<String, String> _groups = <String, String>{}; // site.key -> 分组
  // site.key -> {color:int, glyph:String, image:String(本地路径)}
  Map<String, Map<String, dynamic>> _iconOverrides = <String, Map<String, dynamic>>{};
  bool _dragMode = false;
  String _query = '';
  // 探索页图标持久缓存：下载到 App 文档目录，打开读本地；
  // 不放缓存目录（会被系统清掉，网络不好时全变字母）。
  final Map<String, File> _iconCache = <String, File>{};
  final Set<String> _iconLoading = <String>{};
  Directory? _iconCacheDir; // 长按菜单选「拖动排序」后进入，避免长按冲突
  int _current = -1; // -1 = 入口网格
  bool _chromeVisible = false; // 网页模式下浮层页签是否展开
  Timer? _chromeTimer;


  static const MethodChannel _gecko = MethodChannel('hermes/gecko');
  static const MethodChannel _geckoEvents = MethodChannel('hermes/gecko_events');
  static const MethodChannel _notify = MethodChannel('hermes/notify');
  bool _appResumed = true;

  /// 暗色同步到网页：Gecko 内核 prefers-color-scheme 跟随 App，
  /// 支持暗色的站点自动变暗；原生侧刷新已打开标签即时生效。
  Future<void> _applyDarkToTabs({bool force = false}) async {
    try {
      await _gecko.invokeMethod<bool>(
        'setDark',
        <String, dynamic>{'dark': widget.dark, 'force': force},
      );
    } catch (_) {}
  }

  void _notifyWebMode() {
    widget.onWebModeChanged?.call(_current >= 0);
  }

  /// 把焦点交给当前 GeckoView：先释放 Flutter 输入框的焦点/IME 连接，
  /// 否则网页输入框点了也弹不出键盘；再让原生视图 requestFocus。
  void _focusCurrent() {
    if (_current < 0 || _current >= _tabs.length) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final String tid = _tabs[_current].tid;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _gecko.invokeMethod<bool>('focus', <String, String>{'tid': tid});
        // 非当前标签暂停降耗，当前标签恢复。
        _gecko.invokeMethod<bool>('activeTab', <String, String>{'tid': tid});
      } catch (_) {}
    });
  }

  void _showChrome() {
    _chromeTimer?.cancel();
    setState(() => _chromeVisible = true);
    _chromeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _chromeVisible = false);
    });
  }

  void _hideChrome() {
    _chromeTimer?.cancel();
    if (_chromeVisible) setState(() => _chromeVisible = false);
  }

  @override
  void didUpdateWidget(PortalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dark != widget.dark) {
      _applyDarkToTabs(force: true);
    }
    if (!oldWidget.active && widget.active) {
      unawaited(_takePendingPortal());
      // 回到探索页时再同步一次，防止开关在别的页面切换时原生侧漏收。
      _applyDarkToTabs();
      if (_current >= 0) _focusCurrent();
    }
    if (oldWidget.active && !widget.active) {
      _captureBaselines();
      // 切到对话/文件库：全部网页暂停（含视频），不再后台发热。
      try { _gecko.invokeMethod<bool>('suspendAll'); } catch (_) {}
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _captureBaselines();
      try { _gecko.invokeMethod<bool>('suspendAll'); } catch (_) {}
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_takePendingPortal());
      if (widget.active && _current >= 0) _focusCurrent();
    }
  }

  static int _unreadOf(String title) {
    final RegExpMatch? m =
        RegExp(r'[\(\[【](\d{1,4})[\)\]】]').firstMatch(title);
    return m == null ? 0 : (int.tryParse(m.group(1)!) ?? 0);
  }

  /// 标签进后台时记标题基线，之后标题变化/未读数增加=新消息。
  void _captureBaselines() {
    for (final _OpenTab t in _tabs) {
      t.baselineTitle = t.lastTitle;
      t.baselineUnread = _unreadOf(t.lastTitle);
    }
  }

  bool _tabBackground(int i) =>
      !_appResumed || !widget.active || i != _current;

  void _onTitle(int i, String title) {
    final _OpenTab tab = _tabs[i];
    final bool background = _tabBackground(i);
    if (!background) {
      tab.lastTitle = title;
      tab.baselineTitle = title;
      tab.baselineUnread = _unreadOf(title);
      if (tab.progress >= 100) tab.wasForegroundLoaded = true;
      return;
    }
    final bool bell = title.startsWith('🔔');
    final int unread = _unreadOf(title);
    final bool changed = tab.wasForegroundLoaded &&
        tab.baselineTitle.isNotEmpty &&
        title != tab.baselineTitle &&
        title.trim().isNotEmpty;
    tab.lastTitle = title;
    if (!bell && unread <= tab.baselineUnread && !changed) return;
    final DateTime now = DateTime.now();
    if (tab.lastNotifyAt != null &&
        now.difference(tab.lastNotifyAt!) < const Duration(seconds: 60)) {
      return; // 同标签一分钟最多一条，防标题抖动刷屏
    }
    tab.lastNotifyAt = now;
    tab.baselineTitle = title;
    tab.baselineUnread = unread;
    final String body = bell ? title.substring(1).trim() : title;
    try {
      _notify.invokeMethod<bool>('show', <String, dynamic>{
        'id': 88000 + (tab.tid.hashCode.abs() % 1000),
        'title': '神 · ${tab.site.name} 有新消息',
        'body': body.isEmpty ? '点开查看' : body,
        'portalTid': tab.tid,
      });
    } catch (_) {}
  }

  /// 点系统通知回来：切到探索页对应标签。
  Future<void> _takePendingPortal() async {
    try {
      final String? tid =
          await _notify.invokeMethod<String>('takePendingPortal');
      if (tid == null || tid.isEmpty || !mounted) return;
      final int i = _tabs.indexWhere((_OpenTab t) => t.tid == tid);
      if (i < 0) return;
      widget.onSelectMainTab?.call(2);
      setState(() => _current = i);
      _hideChrome();
      _notifyWebMode();
      _focusCurrent();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _chromeTimer?.cancel();
    super.dispose();
  }

  Future<void> _sendDownloadDir() async {
    try {
      final Directory docs = await getApplicationDocumentsDirectory();
      final Directory dir = Directory('${docs.path}/files');
      if (!await dir.exists()) await dir.create(recursive: true);
      await _gecko.invokeMethod<bool>('setDownloadDir', <String, String>{'path': dir.path});
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sendDownloadDir();
    _applyDarkToTabs();
    _geckoEvents.setMethodCallHandler((MethodCall call) async {
      final Map<dynamic, dynamic> args = call.arguments as Map<dynamic, dynamic>;
      final String tid = (args['tid'] ?? '') as String;
      if (call.method == 'downloadDone' || call.method == 'downloadFailed') {
        if (!mounted) return;
        final String name = (args['value'] ?? '') as String;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(call.method == 'downloadDone' ? '已存入文件库：$name' : '下载失败：$name')),
        );
        if (call.method == 'downloadDone') widget.onDownloadSaved?.call();
        return;
      }
      if (call.method == 'popup') {
        // 登录弹窗开成新标签：原生会话已建好，这里建标签并切过去。
        if (!mounted) return;
        final Map<dynamic, dynamic> v = args['value'] as Map<dynamic, dynamic>;
        final String popupTid = (v['popupTid'] ?? '') as String;
        final String uri = (v['uri'] ?? '') as String;
        if (popupTid.isEmpty || _tabs.any((_OpenTab t) => t.tid == popupTid)) return;
        final String host = Uri.tryParse(uri)?.host ?? '';
        final PortalSite site = PortalSite(
          host.isEmpty ? '登录' : host,
          uri,
          host,
          const Color(0xFF4285F4),
          '登',
          id: popupTid,
        );
        setState(() {
          _tabs.add(_OpenTab(site, parentTid: tid));
          _current = _tabs.length - 1;
        });
        _hideChrome();
        _notifyWebMode();
        _focusCurrent();
        return;
      }
      if (call.method == 'popupClosed') {
        // 登录完成 window.close：关弹窗标签，切回原标签。
        final int pi = _tabs.indexWhere((_OpenTab t) => t.tid == tid);
        if (pi >= 0 && mounted) _close(pi);
        return;
      }
      final int i = _tabs.indexWhere((_OpenTab t) => t.tid == tid);
      if (i < 0 || !mounted) return;
      if (call.method == 'title') {
        _onTitle(i, (args['value'] ?? '').toString());
      } else if (call.method == 'progress') {
        final int v = (args['value'] as num?)?.toInt() ?? 0;
        // 进度节流：变化太小不重绘整页，省电。
        if (v == 100 || (v - _tabs[i].progress).abs() >= 10) {
          setState(() => _tabs[i].progress = v);
        } else {
          _tabs[i].progress = v;
        }
        if (v >= 100 && !_tabBackground(i)) {
          _tabs[i].wasForegroundLoaded = true;
          _tabs[i].baselineTitle = _tabs[i].lastTitle;
          _tabs[i].baselineUnread = _unreadOf(_tabs[i].lastTitle);
        }
      } else if (call.method == 'crash') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_tabs[i].isPopup ? '登录页崩溃，已切回原页面' : '「${_tabs[i].site.name}」页面崩溃，标签已关闭')),
        );
        _close(i);
      }
    });
    _loadCustom();
    unawaited(_preloadIconCache());
  }

  Future<void> _loadCustom() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    try {
      final String? ov = prefs.getString(_kOverrideKey);
      if (ov != null && ov.isNotEmpty) {
        final Map<String, dynamic> m = jsonDecode(ov) as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _overrides.clear();
            m.forEach((String k, dynamic v) => _overrides[k] = v.toString());
          });
        }
      }
    } catch (_) {}
    try {
      final String? ord = prefs.getString(_kOrderKey);
      if (ord != null && ord.isNotEmpty) {
        _order = (jsonDecode(ord) as List<dynamic>).map((dynamic e) => e.toString()).toList();
      }
      final String? grp = prefs.getString(_kGroupKey);
      if (grp != null && grp.isNotEmpty) {
        final Map<String, dynamic> m = jsonDecode(grp) as Map<String, dynamic>;
        _groups = m.map((String k, dynamic v) => MapEntry<String, String>(k, v.toString()));
      }
    } catch (_) {}
    try {
      final String? ic = prefs.getString(_kIconKey);
      if (ic != null && ic.isNotEmpty) {
        final Map<String, dynamic> m = jsonDecode(ic) as Map<String, dynamic>;
        _iconOverrides = m.map((String k, dynamic v) =>
            MapEntry<String, Map<String, dynamic>>(k, Map<String, dynamic>.from(v as Map)));
      }
    } catch (_) {}
    try {
      final String? hidden = prefs.getString(_kHiddenBuiltinKey);
      if (hidden != null && hidden.isNotEmpty) {
        _hiddenBuiltin
          ..clear()
          ..addAll((jsonDecode(hidden) as List<dynamic>).map((dynamic e) => e.toString()));
      }
    } catch (_) {}
    final String? raw = prefs.getString(_kCustomKey);
    if (raw == null || raw.isEmpty) { if (mounted) setState(() {}); return; }
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      final List<PortalSite> sites = <PortalSite>[];
      for (final dynamic e in list) {
        final Map<String, dynamic> m = e as Map<String, dynamic>;
        final String id = (m['id'] ?? '') as String;
        final String name = (m['name'] ?? '') as String;
        final String url = (m['url'] ?? '') as String;
        if (id.isNotEmpty && url.isNotEmpty) {
          sites.add(_customSite(id, name.isEmpty ? (Uri.tryParse(url)?.host ?? url) : name, url));
        }
      }
      if (mounted) {
        setState(() {
          _custom
            ..clear()
            ..addAll(sites);
        });
      }
    } catch (_) {
      // 数据损坏就当没有，不崩。
    }
  }

  Future<void> _saveCustom() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String raw = jsonEncode(_custom
        .map((PortalSite s) => <String, String>{'id': s.id ?? '', 'name': s.name, 'url': s.url})
        .toList());
    await prefs.setString(_kCustomKey, raw);
  }

  Future<void> _saveHiddenBuiltin() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kHiddenBuiltinKey, jsonEncode(_hiddenBuiltin.toList()));
  }

  void _open(PortalSite site) {
    final int existing = _tabs.indexWhere((_OpenTab t) => t.site.key == site.key);
    setState(() {
      if (existing >= 0) {
        _current = existing;
      } else {
        // AndroidView 创建时原生侧建 GeckoSession 并加载网址。
        _tabs.add(_OpenTab(site));
        _current = _tabs.length - 1;
      }
    });
    _hideChrome();
    _notifyWebMode();
    _focusCurrent();
  }

  void _close(int index) {
    final _OpenTab closing = _tabs[index];
    final bool wasCurrent = _current == index;
    // 关原标签时连带关它的登录弹窗标签，不留孤儿会话。
    final List<_OpenTab> doomed = <_OpenTab>[
      closing,
      ..._tabs.where((_OpenTab t) => t.parentTid == closing.tid),
    ];
    for (final _OpenTab t in doomed) {
      try {
        _gecko.invokeMethod<bool>('close', <String, String>{'tid': t.tid});
      } catch (_) {}
    }
    setState(() {
      _tabs.removeWhere((_OpenTab t) => doomed.contains(t));
      if (_tabs.isEmpty) {
        _current = -1;
      } else if (wasCurrent && closing.parentTid != null) {
        // 关的是登录弹窗：切回原标签。
        final int pi = _tabs.indexWhere((_OpenTab t) => t.tid == closing.parentTid);
        _current = pi >= 0 ? pi : _tabs.length - 1;
      } else if (_current >= _tabs.length) {
        _current = _tabs.length - 1;
      }
    });
    _notifyWebMode();
    if (_current >= 0) _focusCurrent();
  }

  Future<void> _handleBack() async {
    if (_current < 0) return;
    bool handled = false;
    try {
      handled = await _gecko.invokeMethod<bool>(
            'goBack',
            <String, String>{'tid': _tabs[_current].tid},
          ) ??
          false;
    } catch (_) {}
    if (!handled) {
      setState(() => _current = -1);
      _hideChrome();
      _notifyWebMode();
    }
  }

  Future<void> _editCustom({PortalSite? existing}) async {
    final TextEditingController nameCtl = TextEditingController(text: existing?.name ?? '');
    final TextEditingController urlCtl = TextEditingController(text: existing?.url ?? '');
    String? error;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text(existing == null ? '添加站点' : '编辑站点'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: nameCtl,
                decoration: const InputDecoration(labelText: '名称（可不填）', hintText: '如：我的博客'),
              ),
              TextField(
                controller: urlCtl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: '网址',
                  hintText: '如：example.com',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                if (_normalizeUrl(urlCtl.text) == null) {
                  setDlg(() => error = '网址不合法');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final String url = _normalizeUrl(urlCtl.text)!;
    final String name = nameCtl.text.trim().isEmpty
        ? (Uri.tryParse(url)?.host ?? url)
        : nameCtl.text.trim();
    setState(() {
      if (existing == null) {
        final String id = 'c${DateTime.now().millisecondsSinceEpoch}';
        _custom.add(_customSite(id, name, url));
      } else {
        final int i = _custom.indexWhere((PortalSite s) => s.id == existing.id);
        if (i >= 0) {
          final PortalSite updated = _customSite(existing.id!, name, url);
          _custom[i] = updated;
          // 已打开的标签同步新名称/网址。
          for (final _OpenTab t in _tabs) {
            if (t.site.key == updated.key) {
              final bool urlChanged = t.site.url != updated.url;
              t.site = updated;
              if (urlChanged) {
                try {
                  _gecko.invokeMethod<bool>('load', <String, String>{'tid': t.tid, 'url': updated.url});
                } catch (_) {}
              }
            }
          }
        }
      }
    });
    await _saveCustom();
  }


  Future<void> _saveIconOverrides() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kIconKey, jsonEncode(_iconOverrides));
  }

  /// 长按图标菜单：编辑网址 / 修改图标 / 拖动排序 / 删除或恢复默认。
  Future<void> _siteMenu(PortalSite site) async {
    final bool isCustom = site.id != null;
    final PortalSite? raw = isCustom
        ? null
        : kAiSites.followedBy(kWebSites).firstWhere(
            (PortalSite x) => x.name == site.name,
            orElse: () => site,
          );
    final bool hasDefault = !isCustom &&
        (_overrides.containsKey(site.name) ||
            _iconOverrides.containsKey(site.key));
    final String? action = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text('编辑「${site.name}」网址'),
              subtitle: Text(site.url, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('修改图标'),
              onTap: () => Navigator.pop(ctx, 'icon'),
            ),
            ListTile(
              leading: const Icon(Icons.open_with),
              title: const Text('拖动排序'),
              subtitle: const Text('进入拖动模式，拖图标换位置，点完成退出'),
              onTap: () => Navigator.pop(ctx, 'drag'),
            ),
            if (!isCustom && hasDefault)
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text('恢复默认'),
                subtitle: const Text('恢复默认网址和图标'),
                onTap: () => Navigator.pop(ctx, 'reset'),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFFF3B30)),
              title: const Text('删除', style: TextStyle(color: Color(0xFFFF3B30))),
              subtitle: Text(isCustom ? '删除这个站点' : '从探索页移除，可在「添加」里恢复'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'drag') {
      setState(() => _dragMode = true);
    } else if (action == 'icon') {
      await _editIcon(site);
    } else if (action == 'edit') {
      if (isCustom) {
        await _editCustom(existing: site);
      } else {
        await _editBuiltinUrl(raw!);
      }
    } else if (action == 'reset') {
      setState(() {
        _overrides.remove(site.name);
        _iconOverrides.remove(site.key);
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kOverrideKey, jsonEncode(_overrides));
      await _saveIconOverrides();
    } else if (action == 'delete') {
      final int ti = _tabs.indexWhere((_OpenTab t) => t.site.key == site.key);
      setState(() {
        if (isCustom) {
          _custom.removeWhere((PortalSite x) => x.id == site.id);
          _iconOverrides.remove(site.key);
        } else {
          // 内置站点只隐藏不真删，网址/图标改动保留，恢复时原样回来。
          _hiddenBuiltin.add(site.name);
        }
      });
      if (ti >= 0) _close(ti);
      _notifyWebMode();
      if (isCustom) {
        await _saveCustom();
        await _saveIconOverrides();
      } else {
        await _saveHiddenBuiltin();
      }
    }
  }

  Future<void> _editBuiltinUrl(PortalSite raw) async {
    final PortalSite site = _effective(raw);
    final TextEditingController urlCtl = TextEditingController(text: site.url);
    String? error;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('编辑「${site.name}」'),
          content: TextField(
            controller: urlCtl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: '网址', errorText: error),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                if (_normalizeUrl(urlCtl.text) == null) {
                  setDlg(() => error = '网址不合法');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() => _overrides[raw.name] = _normalizeUrl(urlCtl.text)!);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kOverrideKey, jsonEncode(_overrides));
    }
  }

  /// 修改图标：选图片，或换底色+字母；可恢复默认。
  Future<void> _editIcon(PortalSite site) async {
    final Map<String, dynamic> cur = _iconOverrides[site.key] ?? <String, dynamic>{};
    Color color = cur['color'] is int ? Color(cur['color'] as int) : site.color;
    final TextEditingController glyphCtl =
        TextEditingController(text: (cur['glyph'] as String?) ?? site.glyph);
    const List<Color> palette = <Color>[
      Color(0xFF2563EB), Color(0xFF059669), Color(0xFFD97706), Color(0xFFDC2626),
      Color(0xFF7C3AED), Color(0xFF0891B2), Color(0xFFDB2777), Color(0xFF4D7C0F),
      Color(0xFF111827), Color(0xFF0F766E), Color(0xFFB45309), Color(0xFF9D174D),
    ];
    final String? action = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDlg) => AlertDialog(
          title: Text('修改「${site.name}」图标'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: Text(
                    glyphCtl.text.isEmpty ? site.glyph : glyphCtl.text,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final Color c in palette)
                    GestureDetector(
                      onTap: () => setDlg(() => color = c),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == c ? Colors.black : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              TextField(
                controller: glyphCtl,
                maxLength: 2,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(labelText: '图标文字（1-2字）'),
                onChanged: (_) => setDlg(() {}),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'reset'),
                child: const Text('恢复默认')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'image'),
                child: const Text('选图片')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, 'save'),
                child: const Text('保存')),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'reset') {
      setState(() => _iconOverrides.remove(site.key));
      await _saveIconOverrides();
    } else if (action == 'save') {
      setState(() {
        _iconOverrides[site.key] = <String, dynamic>{
          'color': color.toARGB32(),
          'glyph': glyphCtl.text.trim().isEmpty ? site.glyph : glyphCtl.text.trim(),
        };
      });
      await _saveIconOverrides();
    } else if (action == 'image') {
      try {
        final PlatformFile? picked = await FilePicker.pickFile(type: FileType.image);
        if (picked == null) return;
        final List<int> bytes = await picked.readAsBytes();
        final Directory docs = await getApplicationDocumentsDirectory();
        final Directory dir = Directory('${docs.path}/portal_icons');
        if (!await dir.exists()) await dir.create(recursive: true);
        final String ext = picked.name.contains('.')
            ? picked.name.substring(picked.name.lastIndexOf('.'))
            : '.png';
        final File f = File(
            '${dir.path}/${site.key.hashCode.abs()}-${DateTime.now().millisecondsSinceEpoch}$ext');
        await f.writeAsBytes(bytes);
        if (!mounted) return;
        setState(() {
          _iconOverrides[site.key] = <String, dynamic>{'image': f.path};
        });
        await _saveIconOverrides();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('选图失败：$e')));
        }
      }
    }
  }

  List<PortalSite> get _allSites => <PortalSite>[
        ...kAiSites.where((PortalSite s) => !_hiddenBuiltin.contains(s.name)).map(_effective),
        ...kWebSites.where((PortalSite s) => !_hiddenBuiltin.contains(s.name)).map(_effective),
        ..._custom,
      ];

  String _groupOf(PortalSite s) {
    final String? g = _groups[s.key];
    if (g != null && kPortalGroups.contains(g)) return g;
    if (kAiSites.any((PortalSite x) => x.name == s.name)) return 'AI 助手';
    if (kWebSites.any((PortalSite x) => x.name == s.name)) return '常用网站';
    return classifySite(s);
  }

  List<PortalSite> _sitesIn(String group) {
    final List<PortalSite> list =
        _allSites.where((PortalSite s) => _groupOf(s) == group).toList();
    int rank(PortalSite s) {
      final int i = _order.indexOf(s.key);
      return i < 0 ? 10000 + _allSites.indexOf(s) : i;
    }
    list.sort((PortalSite a, PortalSite b) => rank(a).compareTo(rank(b)));
    return list;
  }

  Future<void> _saveLayout() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kOrderKey, jsonEncode(_order));
    await prefs.setString(_kGroupKey, jsonEncode(_groups));
  }

  /// 拖到某图标上：插到它前面并归入它的分组；拖到分组标题：挪到该组末尾。
  void _dropOn(PortalSite dragged, PortalSite? target, String group) {
    if (target != null && target.key == dragged.key) return;
    // 以当前可见顺序为基准重排（先算再改分组），未拖过的相对位置不变。
    final List<String> visible = <String>[
      for (final String g in kPortalGroups)
        ..._sitesIn(g).map((PortalSite s) => s.key),
    ];
    setState(() {
      _groups[dragged.key] = group;
      final List<String> keys = _allSites.map((PortalSite s) => s.key).toList();
      _order = visible.where(keys.contains).toList();
      _order.remove(dragged.key);
      if (target == null) {
        // 组末尾：插到该组最后一个之后（没有则放最后）。
        final List<PortalSite> inGroup = _sitesIn(group)
            .where((PortalSite s) => s.key != dragged.key)
            .toList();
        if (inGroup.isEmpty) {
          _order.add(dragged.key);
        } else {
          _order.insert(_order.indexOf(inGroup.last.key) + 1, dragged.key);
        }
      } else {
        _order.insert(_order.indexOf(target.key), dragged.key);
      }
    });
    _saveLayout();
  }

  PortalSite _effective(PortalSite s) {
    final String? url = _overrides[s.name];
    if (url == null || url.isEmpty) return s;
    return PortalSite(s.name, url, Uri.tryParse(url)?.host ?? s.domain, s.color, s.glyph);
  }

  Future<Directory> _faviconDir() async {
    if (_iconCacheDir != null) return _iconCacheDir!;
    // 图标放文档目录持久保存：缓存目录会被系统/清缓存删掉，
    // 一删网络不好时就全变字母兜底（真机反馈）。
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${docs.path}/portal_favicons');
    if (!await dir.exists()) await dir.create(recursive: true);
    // 旧版缓存目录里已下载的图标搬过来，不重复下载。
    try {
      final Directory cache = await getApplicationCacheDirectory();
      final Directory oldDir = Directory('${cache.path}/portal_favicons');
      if (await oldDir.exists()) {
        await for (final FileSystemEntity e in oldDir.list()) {
          if (e is File) {
            final File target =
                File('${dir.path}/${e.uri.pathSegments.last}');
            if (!await target.exists() && await e.length() > 0) {
              await e.copy(target.path);
            }
          }
        }
      }
    } catch (_) {}
    _iconCacheDir = dir;
    return dir;
  }

  String _faviconName(PortalSite site) =>
      '${site.domain.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.png';

  /// 启动时把已缓存图标一次性读进内存，打开探索页直接显示真图标，
  /// 不等逐个异步查文件、更不等网络。
  Future<void> _preloadIconCache() async {
    try {
      final Directory dir = await _faviconDir();
      await for (final FileSystemEntity e in dir.list()) {
        if (e is File && await e.length() > 0) {
          String name = e.uri.pathSegments.last;
          if (name.endsWith('.png')) {
            name = name.substring(0, name.length - 4);
          }
          _iconCache[name] = e;
        }
      }
      if (mounted && _iconCache.isNotEmpty) setState(() {});
    } catch (_) {}
  }

  bool _looksLikeImage(List<int> b) {
    if (b.length < 100) return false;
    bool starts(List<int> magic) {
      if (b.length < magic.length) return false;
      for (int i = 0; i < magic.length; i++) {
        if (b[i] != magic[i]) return false;
      }
      return true;
    }
    return starts(const <int>[0x89, 0x50, 0x4E, 0x47]) || // PNG
        starts(const <int>[0xFF, 0xD8, 0xFF]) || // JPEG
        starts(const <int>[0x47, 0x49, 0x46, 0x38]) || // GIF
        (b.length > 12 &&
            starts(const <int>[0x52, 0x49, 0x46, 0x46]) &&
            b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50); // WebP
  }

  Future<List<int>?> _downloadIcon(Uri uri) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest req =
          await client.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set(HttpHeaders.userAgentHeader,
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36');
      final HttpClientResponse resp =
          await req.close().timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final List<int> bytes = await resp
          .fold<List<int>>(<int>[], (List<int> a, List<int> b) => a..addAll(b))
          .timeout(const Duration(seconds: 8));
      return _looksLikeImage(bytes) ? bytes : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  void _ensureIconCached(PortalSite site) {
    if (site.domain.isEmpty ||
        _iconCache.containsKey(site.domain) ||
        _iconLoading.contains(site.domain)) {
      return;
    }
    _iconLoading.add(site.domain);
    () async {
      try {
        final Directory dir = await _faviconDir();
        final File f = File('${dir.path}/${_faviconName(site)}');
        if (await f.exists() && await f.length() > 0) {
          _iconCache[site.domain] = f;
          return;
        }
        // 多源依次试：单一 Google 图标服务网络不稳时全灭，
        // DuckDuckGo 与站点直连兜底。成功一次就持久缓存，之后不再走网络。
        final List<Uri> sources = <Uri>[
          Uri.parse(
              'https://icons.duckduckgo.com/ip3/${site.domain}.ico'),
          Uri.parse(
              'https://www.google.com/s2/favicons?domain=${site.domain}&sz=128'),
          Uri.parse('https://${site.domain}/apple-touch-icon.png'),
          Uri.parse('https://${site.domain}/favicon.ico'),
        ];
        for (final Uri uri in sources) {
          final List<int>? bytes = await _downloadIcon(uri);
          if (bytes == null) continue;
          final File tmp = File('${f.path}.tmp');
          await tmp.writeAsBytes(bytes, flush: true);
          await tmp.rename(f.path);
          _iconCache[site.domain] = f;
          break;
        }
      } catch (_) {
        // 全下不到才显示字母兜底，下次打开再试；已缓存的永不回退。
      } finally {
        _iconLoading.remove(site.domain);
        if (mounted && _iconCache.containsKey(site.domain)) setState(() {});
      }
    }();
  }

  Widget _icon(PortalSite site, double size) {
    final Map<String, dynamic>? ov = _iconOverrides[site.key];
    final String? imagePath = ov?['image'] as String?;
    final Color bg = ov?['color'] is int ? Color(ov!['color'] as int) : site.color;
    final String glyph = (ov?['glyph'] as String?) ?? site.glyph;
    Widget fallback() => Center(
          child: Text(
            glyph,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.42,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: imagePath != null && imagePath.isNotEmpty
          ? Image.file(File(imagePath), fit: BoxFit.cover,
              errorBuilder: (BuildContext c, Object e, StackTrace? st) => fallback())
          : ov != null
              ? fallback()
              : _cachedIcon(site, fallback),
    );
  }

  Widget _cachedIcon(PortalSite site, Widget Function() fallback) {
    final File? f = _iconCache[site.domain];
    if (f != null) {
      return Image.file(f, fit: BoxFit.cover,
          errorBuilder: (BuildContext c, Object e, StackTrace? st) {
        _iconCache.remove(site.domain);
        return fallback();
      });
    }
    _ensureIconCached(site);
    return fallback();
  }

  Widget _tile(PortalSite s) {
    final Widget body = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _icon(s, 52),
        const SizedBox(height: 6),
        Text(s.name, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
    final Widget feedback = Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _icon(s, 64),
          const SizedBox(height: 4),
          Text(s.name, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
    return DragTarget<PortalSite>(
      onAcceptWithDetails: (DragTargetDetails<PortalSite> d) =>
          _dropOn(d.data, s, _groupOf(s)),
      builder: (BuildContext ctx, List<PortalSite?> cand, List<dynamic> rej) =>
          Container(
        decoration: cand.isNotEmpty
            ? BoxDecoration(
                border: Border.all(color: const Color(0xFF2563EB), width: 2),
                borderRadius: BorderRadius.circular(16),
              )
            : null,
        child: _dragMode
            ? Draggable<PortalSite>(
                data: s,
                feedback: feedback,
                childWhenDragging: Opacity(opacity: 0.3, child: body),
                child: body,
              )
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _open(s),
                onLongPress: () => _siteMenu(s),
                child: body,
              ),
      ),
    );
  }

  Future<void> _addMenu() async {
    if (_hiddenBuiltin.isEmpty) {
      await _editCustom();
      return;
    }
    final List<PortalSite> hidden = kAiSites
        .followedBy(kWebSites)
        .where((PortalSite s) => _hiddenBuiltin.contains(s.name))
        .toList();
    final String? action = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('添加自定义站点'),
                onTap: () => Navigator.pop(ctx, 'add'),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('恢复已删除的内置站点', style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ),
              ),
              for (final PortalSite s in hidden)
                ListTile(
                  leading: _icon(_effective(s), 36),
                  title: Text(s.name),
                  subtitle: Text(_effective(s).url, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.restart_alt),
                  onTap: () => Navigator.pop(ctx, 'restore:${s.name}'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'add') {
      await _editCustom();
    } else if (action.startsWith('restore:')) {
      setState(() => _hiddenBuiltin.remove(action.substring('restore:'.length)));
      await _saveHiddenBuiltin();
    }
  }

  Widget _addTile() {
    return InkWell(
      onTap: () => _addMenu(),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.add,
                size: 28,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          const Text('添加', style: TextStyle(fontSize: 12), maxLines: 1),
        ],
      ),
    );
  }

  Widget _grid(String title, List<Widget> tiles) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DragTarget<PortalSite>(
          onAcceptWithDetails: (DragTargetDetails<PortalSite> d) =>
              _dropOn(d.data, null, title),
          builder: (BuildContext ctx, List<PortalSite?> cand, List<dynamic> rej) =>
              Container(
            width: double.infinity,
            color: cand.isNotEmpty ? const Color(0x1A2563EB) : null,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(title, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        ),
        GridView.count(
          crossAxisCount: 5,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          mainAxisSpacing: 14,
          crossAxisSpacing: 8,
          childAspectRatio: 0.78,
          children: tiles,
        ),
      ],
    );
  }

  Widget _siteChips() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        children: <Widget>[
          ChoiceChip(
            label: const Text('探索'),
            selected: _current < 0,
            onSelected: (_) {
              setState(() => _current = -1);
              _hideChrome();
              _notifyWebMode();
            },
          ),
          const SizedBox(width: 6),
          for (int i = 0; i < _tabs.length; i++) ...<Widget>[
            InputChip(
              avatar: _icon(_tabs[i].site, 20),
              label: Text(_tabs[i].site.name),
              selected: _current == i,
              onPressed: () {
                setState(() => _current = i);
                _hideChrome();
                _notifyWebMode();
                _focusCurrent();
              },
              onDeleted: () => _close(i),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _gridView() {
    Widget tileFor(PortalSite s) => _tile(s);

    final String q = _query.trim().toLowerCase();
    bool match(PortalSite s) =>
        q.isEmpty ||
        s.name.toLowerCase().contains(q) ||
        s.domain.toLowerCase().contains(q);
    return ListView(
      physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics()),
      children: <Widget>[
        if (_tabs.isNotEmpty) _siteChips(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
          child: TextField(
            onChanged: (String v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: '搜索站点',
              prefixIcon: Icon(Icons.search),
              contentPadding: EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                    _dragMode ? '拖动模式：拖图标换位置，可拖到别的分组' : '长按图标弹出菜单',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
              if (_dragMode)
                FilledButton(
                  onPressed: () => setState(() => _dragMode = false),
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                  child: const Text('完成'),
                ),
            ],
          ),
        ),
        for (final String g in kPortalGroups)
          if ((g == '我的站点' && q.isEmpty) ||
              _sitesIn(g).where(match).isNotEmpty)
            _grid(g, <Widget>[
              ..._sitesIn(g).where(match).map(tileFor),
              if (g == '我的站点' && q.isEmpty) _addTile(),
            ]),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            '点图标在 App 内全屏打开，可同时开多个；网页右边缘小按钮展开页签切换。登录态保留。长按图标可编辑网址、修改图标、拖动排序或删除；删掉的内置站点可在「添加」里恢复。',
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool showingWeb = _current >= 0;
    return PopScope(
      canPop: !widget.active || !showingWeb,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _handleBack();
      },
      child: !showingWeb
          ? _gridView()
          : Stack(
              children: <Widget>[
                Positioned.fill(
                  child: IndexedStack(
                    index: _current,
                    children: _tabs
                        .map(
                          // 必须用 Hybrid Composition（initExpensiveAndroidView）：
                          // 默认 AndroidView 是虚拟显示/TLHC，GeckoView 不在真实
                          // 视图层级里，点网页输入框 IME 弹不出来（真机实测）。
                          (_OpenTab t) => PlatformViewLink(
                            key: ValueKey<String>(t.tid),
                            viewType: 'hermes/gecko',
                            surfaceFactory: (
                              BuildContext context,
                              PlatformViewController controller,
                            ) {
                              return AndroidViewSurface(
                                controller:
                                    controller as AndroidViewController,
                                gestureRecognizers:
                                    const <Factory<
                                      OneSequenceGestureRecognizer
                                    >>{},
                                hitTestBehavior:
                                    PlatformViewHitTestBehavior.opaque,
                              );
                            },
                            onCreatePlatformView: (
                              PlatformViewCreationParams params,
                            ) {
                              return PlatformViewsService
                                  .initExpensiveAndroidView(
                                    id: params.id,
                                    viewType: 'hermes/gecko',
                                    layoutDirection: TextDirection.ltr,
                                    creationParams: <String, dynamic>{
                                      'tid': t.tid,
                                      'url': t.site.url,
                                      'dark': widget.dark,
                                    },
                                    creationParamsCodec:
                                        const StandardMessageCodec(),
                                    onFocus: () {
                                      params.onFocusChanged(true);
                                    },
                                  )
                                ..addOnPlatformViewCreatedListener(
                                  params.onPlatformViewCreated,
                                )
                                ..create();
                            },
                          ),
                        )
                        .toList(),
                  ),
                ),
                if (_tabs[_current].progress < 100)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      value: _tabs[_current].progress / 100,
                    ),
                  ),
                // 右边缘浮动小按钮：半靠边、半透明，不挡网页。
                if (!_chromeVisible)
                  Positioned(
                    right: 0,
                    top: MediaQuery.of(context).size.height * 0.38,
                    child: GestureDetector(
                      onTap: _showChrome,
                      child: Container(
                        width: 28,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(14),
                            bottomLeft: Radius.circular(14),
                          ),
                        ),
                        child: const Center(
                          child: Text(
                            '操\n作',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // 展开的浮层：主站页签 + 已开站点标签，4 秒无操作自动收起。
                if (_chromeVisible)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Material(
                      color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.96),
                      elevation: 4,
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: SegmentedButton<int>(
                                segments: const <ButtonSegment<int>>[
                                  ButtonSegment<int>(value: 0, label: Text('对话')),
                                  ButtonSegment<int>(value: 1, label: Text('文件库')),
                                  ButtonSegment<int>(value: 2, label: Text('探索')),
                                ],
                                selected: const <int>{2},
                                      onSelectionChanged: (Set<int> selected) {
                                        _hideChrome();
                                        if (selected.first != 2) {
                                          widget.onSelectMainTab?.call(selected.first);
                                        }
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.refresh),
                                    tooltip: '刷新',
                                    onPressed: _current >= 0
                                        ? () {
                                            _gecko.invokeMethod<bool>(
                                              'reload',
                                              <String, String>{'tid': _tabs[_current].tid},
                                            );
                                            _hideChrome();
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                            _siteChips(),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
