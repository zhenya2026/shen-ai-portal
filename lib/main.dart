import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config_backup.dart';
import 'portal.dart';
import 'settings.dart';
import 'setup.dart';

const String kDefaultUrl = '';
const String kDefaultKey = '';
const String kDefaultModel = 'hermes-agent';
const String kDeepSeekKey = '';
const int kSendFileLimit = 8000;
const String kServerFilesUrl = '';
const String kServerFilesUser = '';
const String kServerFilesPassword = '';

String gFilesUrl = kServerFilesUrl;
String gFilesUser = kServerFilesUser;
String gFilesPass = kServerFilesPassword;
String gProvider = 'DeepSeek';

const Color kAccent = Color(0xFF007AFF);
const Color kErrorText = Color(0xFFFF3B30);
// Apple-style palette: white base / pure-black dark, swapped on toggle.
bool kDark = false;
Color kBg = const Color(0xFFFBFBFC);
Color kCard = const Color(0xFFF2F2F7);
Color kUserBubble = const Color(0xFFE8F1FE);
Color kErrorBg = const Color(0xFFFFE9E8);
Color kText = const Color(0xFF111111);
Color kDim = const Color(0xFF8E8E93);
Color kLine = const Color(0xFFE5E5EA);
Color kReasonBg = const Color(0xFFF2F2F7);
Color kGlass = const Color(0xBFFFFFFF);

void applyPalette(bool dark) {
  kDark = dark;
  if (dark) {
    kBg = const Color(0xFF000000);
    kCard = const Color(0xFF1C1C1E);
    kUserBubble = const Color(0xFF0A3D91);
    kErrorBg = const Color(0xFF3A1715);
    kText = const Color(0xFFFFFFFF);
    kDim = const Color(0xFF98989F);
    kLine = const Color(0xFF2C2C2E);
    kReasonBg = const Color(0xFF1C1C1E);
    kGlass = const Color(0xB31C1C1E);
  } else {
    kBg = const Color(0xFFFBFBFC);
    kCard = const Color(0xFFF2F2F7);
    kUserBubble = const Color(0xFFE8F1FE);
    kErrorBg = const Color(0xFFFFE9E8);
    kText = const Color(0xFF111111);
    kDim = const Color(0xFF8E8E93);
    kLine = const Color(0xFFE5E5EA);
    kReasonBg = const Color(0xFFF2F2F7);
    kGlass = const Color(0xBFFFFFFF);
  }
}

/// Frosted-glass surface (Apple style), dark/light aware.
Widget glass({required Widget child, double radius = 20}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
      child: Container(
        decoration: BoxDecoration(
          color: kGlass,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: kLine.withValues(alpha: 0.7)),
        ),
        child: child,
      ),
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 32 << 20;
  PaintingBinding.instance.imageCache.maximumSize = 100;
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  runApp(const HermesApp());
}

/// iOS-style elastic scrolling with a small overscroll bounce everywhere.
class _AppleScrollBehavior extends ScrollBehavior {
  const _AppleScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
        decelerationRate: ScrollDecelerationRate.fast,
      );
  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

class HermesApp extends StatefulWidget {
  const HermesApp({super.key});

  @override
  State<HermesApp> createState() => _HermesAppState();
}

class _HermesAppState extends State<HermesApp> {
  bool _dark = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((SharedPreferences prefs) {
      final bool dark = prefs.getBool('dark_mode') ?? false;
      if (mounted && dark != _dark) {
        setState(() {
          _dark = dark;
          applyPalette(dark);
        });
      }
    });
  }

  Future<void> _toggleDark() async {
    setState(() {
      _dark = !_dark;
      applyPalette(_dark);
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', _dark);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: kAccent,
      brightness: _dark ? Brightness.dark : Brightness.light,
      surface: kBg,
    );
    return MaterialApp(
      title: '神',
      scrollBehavior: const _AppleScrollBehavior(),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: _dark ? Brightness.dark : Brightness.light,
        colorScheme: scheme.copyWith(
          primary: kAccent,
          surface: kBg,
          onSurface: kText,
          onSurfaceVariant: kDim,
          outline: kLine,
          error: kErrorText,
        ),
        scaffoldBackgroundColor: kBg,
        canvasColor: kBg,
        cardColor: kCard,
        dividerColor: kLine,
        fontFamilyFallback: const <String>[
          'Noto Sans CJK SC',
          'Noto Sans SC',
          'Roboto',
        ],
        textTheme: TextTheme(
          headlineMedium: TextStyle(color: kText, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.5),
          titleLarge: TextStyle(color: kText, fontSize: 20, fontWeight: FontWeight.w600),
          titleMedium: TextStyle(color: kText, fontSize: 17, fontWeight: FontWeight.w500),
          bodyLarge: TextStyle(color: kText, fontSize: 17, height: 1.45),
          bodyMedium: TextStyle(color: kText, fontSize: 15, height: 1.45),
          bodySmall: TextStyle(color: kDim, fontSize: 13, height: 1.4),
          labelLarge: TextStyle(color: kText, fontSize: 15, fontWeight: FontWeight.w500),
          labelMedium: TextStyle(color: kDim, fontSize: 13),
          labelSmall: TextStyle(color: kDim, fontSize: 12),
        ),
        iconTheme: IconThemeData(color: kText, size: 22),
        appBarTheme: AppBarTheme(
          backgroundColor: kGlass,
          foregroundColor: kText,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(color: kText, fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3),
          iconTheme: IconThemeData(color: kText),
        ),
        drawerTheme: DrawerThemeData(
          backgroundColor: kBg,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
          ),
        ),
        cardTheme: CardThemeData(
          color: kCard,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        listTileTheme: ListTileThemeData(
          textColor: kText,
          iconColor: kText,
          subtitleTextStyle: TextStyle(color: kDim, fontSize: 13),
          titleTextStyle: TextStyle(color: kText, fontSize: 17, fontWeight: FontWeight.w400),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: kDark ? kCard : Colors.white,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(color: kText, fontSize: 18, fontWeight: FontWeight.w600),
          contentTextStyle: TextStyle(color: kText, fontSize: 15, height: 1.45),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: kDark ? kCard : Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: kDark ? const Color(0xFF2C2C2E) : const Color(0xFF1C1C1E),
          contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: kCard,
          selectedColor: kAccent,
          labelStyle: TextStyle(color: kText, fontSize: 13),
          secondaryLabelStyle: const TextStyle(color: Colors.white, fontSize: 13),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith<Color?>(
              (Set<WidgetState> s) => s.contains(WidgetState.selected) ? kText : kCard),
            foregroundColor: WidgetStateProperty.resolveWith<Color?>(
              (Set<WidgetState> s) => s.contains(WidgetState.selected) ? kBg : kText),
            side: const WidgetStatePropertyAll<BorderSide>(BorderSide.none),
            shape: WidgetStatePropertyAll<OutlinedBorder>(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: kAccent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: kText,
            backgroundColor: kCard,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: kAccent),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: kText),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
          trackColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> s) => s.contains(WidgetState.selected) ? const Color(0xFF34C759) : kLine),
          trackOutlineColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: kAccent,
          thumbColor: Colors.white,
          inactiveTrackColor: kLine,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(color: kAccent),
        dividerTheme: DividerThemeData(color: kLine, thickness: 0.6, space: 1),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kCard,
          hintStyle: TextStyle(color: kDim),
          labelStyle: TextStyle(color: kDim),
          prefixIconColor: kDim,
          suffixIconColor: kDim,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: kAccent, width: 1.4),
          ),
        ),
        pageTransitionsTheme: PageTransitionsTheme(
          builders: <TargetPlatform, PageTransitionsBuilder>{
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
            TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
            TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
          },
        ),
      ),
      home: HomePage(dark: _dark, onToggleDark: _toggleDark),
    );
  }
}

class AppSettings {
  AppSettings({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    required this.deepSeekKey,
  });

  String baseUrl;
  String apiKey;
  String model;
  String deepSeekKey;

  AppSettings copy() => AppSettings(
    baseUrl: baseUrl,
    apiKey: apiKey,
    model: model,
    deepSeekKey: deepSeekKey,
  );

  static AppSettings defaults() => AppSettings(
    baseUrl: kDefaultUrl,
    apiKey: kDefaultKey,
    model: kDefaultModel,
    deepSeekKey: kDeepSeekKey,
  );

  static Future<AppSettings> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    gProvider = prefs.getString('model_provider') ?? 'DeepSeek';
    final String savedBase = prefs.getString('base_url') ?? '';
    final String fu = prefs.getString('files_user') ?? '';
    if (fu.isNotEmpty) {
      gFilesUser = fu;
      gFilesPass = prefs.getString('files_pass') ?? '';
      final String b = savedBase.isEmpty ? kDefaultUrl : savedBase;
      gFilesUrl = '${b.replaceAll(RegExp(r'/+$'), '')}/files/';
    }
    return AppSettings(
      baseUrl: savedBase.isEmpty ? kDefaultUrl : savedBase,
      apiKey: (prefs.getString('api_key') ?? '').isEmpty ? kDefaultKey : prefs.getString('api_key')!,
      model: prefs.getString('model') ?? kDefaultModel,
      deepSeekKey: (prefs.getString('deepseek_key') ?? '').isEmpty ? kDeepSeekKey : prefs.getString('deepseek_key')!,
    );
  }

  Future<void> save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('base_url', baseUrl);
    await prefs.setString('api_key', apiKey);
    await prefs.setString('model', model);
    await prefs.setString('deepseek_key', deepSeekKey);
  }
}

class ChatMessage {
  ChatMessage({
    String? id,
    required this.role,
    required this.content,
    this.reasoning = '',
    this.isError = false,
    this.canRetry = false,
    this.isStreaming = false,
    this.imagePath = '',
    List<String>? imagePaths,
    List<String>? activity,
    DateTime? createdAt,
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
       imagePaths = imagePaths ?? (imagePath.isEmpty ? <String>[] : <String>[imagePath]),
       activity = activity ?? <String>[],
       createdAt = createdAt ?? DateTime.now();

  final String id;
  final String role;
  String content;
  String reasoning;
  final bool isError;
  final bool canRetry;
  bool isStreaming;
  final String imagePath;
  final List<String> imagePaths;
  List<String> activity;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'role': role,
    'content': content,
    'reasoning': reasoning,
    'isError': isError,
    'canRetry': canRetry,
    'isStreaming': isStreaming,
    'createdAt': createdAt.toIso8601String(),
    'imagePath': imagePath,
    'imagePaths': imagePaths,
    'activity': activity,
  };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id']?.toString(),
      role: (json['role'] ?? 'assistant').toString(),
      content: (json['content'] ?? '').toString(),
      reasoning: (json['reasoning'] ?? '').toString(),
      imagePath: (json['imagePath'] ?? '').toString(),
      imagePaths: json['imagePaths'] is List
          ? (json['imagePaths'] as List).map((dynamic e) => e.toString()).toList()
          : null,
      isError: json['isError'] == true,
      canRetry: json['canRetry'] == true,
      isStreaming: json['isStreaming'] == true,
      activity: json['activity'] is List
          ? (json['activity'] as List).map((dynamic e) => e.toString()).toList()
          : <String>[],
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()),
    );
  }
}

class _PendingImage {
  _PendingImage(this.file, this.bytes);
  final File file;
  final List<int> bytes;
}

class Conversation {
  Conversation({
    String? id,
    this.customTitle = '',
    List<String>? activity,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ChatMessage>? displayMessages,
    List<Map<String, String>>? apiMessages,
    this.usedTokens = 0,
    this.lastFailedText = '',
    this.usageRequests = 0,
    this.usagePrompt = 0,
    this.usageCompletion = 0,
    this.usageCached = 0,
    this.usageCachedKnown = false,
    this.lastUsage,
  }) : id =
           id ??
           '${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(999999)}',
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       displayMessages = displayMessages ?? <ChatMessage>[],
       apiMessages = apiMessages ?? <Map<String, String>>[],
       activity = activity ?? <String>[];

  final String id;
  String customTitle;
  List<String> activity;
  final DateTime createdAt;
  DateTime updatedAt;
  final List<ChatMessage> displayMessages;
  final List<Map<String, String>> apiMessages;
  int usedTokens;
  String lastFailedText;
  int usageRequests;
  int usagePrompt;
  int usageCompletion;
  int usageCached;
  bool usageCachedKnown;
  Map<String, dynamic>? lastUsage;

  factory Conversation.fresh() {
    final Conversation conversation = Conversation();
    conversation.displayMessages.add(
      ChatMessage(
        role: 'assistant',
        content: '你好，我是 Hermes。直接发消息吧。点左上消息泡看旁聊，下方「文件库」可存文件、下载服务器文件。',
      ),
    );
    return conversation;
  }

  String get title {
    if (customTitle.trim().isNotEmpty) return customTitle.trim();
    for (final ChatMessage message in displayMessages) {
      if (message.role == 'user' && message.content.trim().isNotEmpty) {
        String first = message.content.trim().split('\n').first.trim();
        first = first.replaceFirst(RegExp(r'^【文件：[^】]+】\s*'), '');
        if (first.runes.length > 24) {
          first = '${String.fromCharCodes(first.runes.take(24))}…';
        }
        return first.isEmpty ? '新对话' : first;
      }
    }
    return '新对话';
  }

  String get preview {
    for (final ChatMessage message in displayMessages.reversed) {
      final String text = message.content.trim().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      if (text.isEmpty) continue;
      if (displayMessages.length == 1 && message.role == 'assistant') {
        return '暂无消息';
      }
      return text.runes.length > 42
          ? '${String.fromCharCodes(text.runes.take(42))}…'
          : text;
    }
    return '暂无消息';
  }

  void touch() => updatedAt = DateTime.now();

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'customTitle': customTitle,
    'activity': activity,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'usedTokens': usedTokens,
    'lastFailedText': lastFailedText,
    'usageRequests': usageRequests,
    'usagePrompt': usagePrompt,
    'usageCompletion': usageCompletion,
    'usageCached': usageCached,
    'usageCachedKnown': usageCachedKnown,
    'lastUsage': lastUsage,
    'displayMessages': displayMessages
        .map((ChatMessage m) => m.toJson())
        .toList(),
    'apiMessages': apiMessages,
  };

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final List<ChatMessage> display = <ChatMessage>[];
    final dynamic rawDisplay = json['displayMessages'];
    if (rawDisplay is List) {
      for (final dynamic item in rawDisplay) {
        if (item is Map) {
          display.add(ChatMessage.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final List<Map<String, String>> api = <Map<String, String>>[];
    final dynamic rawApi = json['apiMessages'];
    if (rawApi is List) {
      for (final dynamic item in rawApi) {
        if (item is Map) {
          api.add(<String, String>{
            'role': (item['role'] ?? 'user').toString(),
            'content': (item['content'] ?? '').toString(),
          });
        }
      }
    }
    return Conversation(
      id: json['id']?.toString(),
      customTitle: (json['customTitle'] ?? '').toString(),
      activity: json['activity'] is List
          ? (json['activity'] as List).map((dynamic e) => e.toString()).toList()
          : <String>[],
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()),
      updatedAt: DateTime.tryParse((json['updatedAt'] ?? '').toString()),
      displayMessages: display,
      apiMessages: api,
      usedTokens: json['usedTokens'] is num
          ? (json['usedTokens'] as num).toInt()
          : 0,
      lastFailedText: (json['lastFailedText'] ?? '').toString(),
      usageRequests: (json['usageRequests'] as num?)?.toInt() ?? 0,
      usagePrompt: (json['usagePrompt'] as num?)?.toInt() ?? 0,
      usageCompletion: (json['usageCompletion'] as num?)?.toInt() ?? 0,
      usageCached: (json['usageCached'] as num?)?.toInt() ?? 0,
      usageCachedKnown: json['usageCachedKnown'] == true,
      lastUsage: json['lastUsage'] is Map
          ? Map<String, dynamic>.from(json['lastUsage'] as Map)
          : null,
    );
  }
}

class ConversationStore {
  static Future<File> _file() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/conversations.json');
  }

  static Future<({List<Conversation> conversations, String currentId})>
  load() async {
    try {
      final File file = await _file();
      if (await file.exists()) {
        final dynamic decoded = jsonDecode(await file.readAsString());
        if (decoded is Map && decoded['conversations'] is List) {
          final List<Conversation> conversations = <Conversation>[];
          for (final dynamic item in decoded['conversations'] as List) {
            if (item is Map) {
              conversations.add(
                Conversation.fromJson(Map<String, dynamic>.from(item)),
              );
            }
          }
          if (conversations.isNotEmpty) {
            conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
            String currentId = (decoded['currentId'] ?? '').toString();
            if (!conversations.any((c) => c.id == currentId)) {
              currentId = conversations.first.id;
            }
            return (conversations: conversations, currentId: currentId);
          }
        }
      }
    } catch (_) {
      // Corrupt local history should not prevent the app from opening.
    }
    final Conversation fresh = Conversation.fresh();
    return (conversations: <Conversation>[fresh], currentId: fresh.id);
  }

  static Future<void> save(
    List<Conversation> conversations,
    String currentId,
  ) async {
    final File file = await _file();
    final String text = jsonEncode(<String, dynamic>{
      'currentId': currentId,
      'conversations': conversations
          .map((Conversation c) => c.toJson())
          .toList(),
    });
    await file.writeAsString(text, encoding: utf8, flush: true);
  }
}

enum ApiErrorKind { connection, timeout, http, format, cancelled, other }

class ApiException implements Exception {
  ApiException(this.message, {this.kind = ApiErrorKind.other});
  final String message;
  final ApiErrorKind kind;
  @override
  String toString() => message;
}

class ChatCancellation {
  bool cancelled = false;
  HttpClient? _client;

  void attach(HttpClient client) {
    _client = client;
    if (cancelled) client.close(force: true);
  }

  void cancel() {
    cancelled = true;
    _client?.close(force: true);
  }

  void throwIfCancelled() {
    if (cancelled) {
      throw ApiException('已取消等待。', kind: ApiErrorKind.cancelled);
    }
  }
}

class JobUnsupported implements Exception {}

class ChatResult {
  ChatResult({
    required this.content,
    required this.reasoning,
    this.totalTokens,
    this.usage,
  });
  final String content;
  final String reasoning;
  final int? totalTokens;
  final Map<String, dynamic>? usage;
}

/// Cached-token count from a usage map, or -1 when the gateway does not
/// return any cache field (Hermes gateway measured: none).
int cachedTokensOf(Map<String, dynamic>? usage) {
  if (usage == null) return -1;
  int? pick(dynamic v) => v is num ? v.toInt() : null;
  final int? a = pick(usage['prompt_cache_hit_tokens']);
  if (a != null) return a;
  final dynamic details = usage['prompt_tokens_details'];
  if (details is Map) {
    final int? b = pick(details['cached_tokens']);
    if (b != null) return b;
  }
  final dynamic inputDetails = usage['input_tokens_details'];
  if (inputDetails is Map) {
    final int? c = pick(inputDetails['cached_tokens']);
    if (c != null) return c;
  }
  final int? d = pick(usage['cache_read_input_tokens']);
  if (d != null) return d;
  final int? e = pick(usage['cached_tokens']);
  if (e != null) return e;
  return -1;
}

class ApiClient {
  static String _trimBase(String raw) {
    String base = raw.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    return base;
  }

  static Uri chatUri(String rawBase) {
    final String base = _trimBase(rawBase);
    if (base.endsWith('/v1/chat/completions')) return Uri.parse(base);
    if (base.endsWith('/v1')) return Uri.parse('$base/chat/completions');
    return Uri.parse('$base/v1/chat/completions');
  }

  static Uri modelsUri(String rawBase) {
    final String base = _trimBase(rawBase);
    if (base.endsWith('/v1/chat/completions')) {
      return Uri.parse(
        '${base.substring(0, base.length - '/chat/completions'.length)}/models',
      );
    }
    if (base.endsWith('/v1')) return Uri.parse('$base/models');
    return Uri.parse('$base/v1/models');
  }

  static Future<dynamic> _requestJson({
    required Uri uri,
    required String apiKey,
    String method = 'GET',
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 30),
    ChatCancellation? cancellation,
  }) async {
    if (!uri.hasScheme || uri.host.isEmpty) {
      throw ApiException('服务器地址不完整，请到设置里检查 Base URL。');
    }
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    cancellation?.attach(client);
    final DateTime deadline = DateTime.now().add(timeout);
    Duration remaining() {
      final Duration left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout);
      }
      return left;
    }

    try {
      cancellation?.throwIfCancelled();
      final HttpClientRequest request = await client
          .openUrl(method, uri)
          .timeout(remaining());
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (apiKey.trim().isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${apiKey.trim()}',
        );
      }
      if (body != null) {
        final List<int> bytes = utf8.encode(jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.headers.contentLength = bytes.length;
        request.add(bytes);
      }
      final HttpClientResponse response = await request.close().timeout(
        remaining(),
      );
      final String text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(remaining());
      dynamic decoded;
      if (text.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(text);
        } on FormatException {
          throw ApiException(
            '服务器返回了看不懂的内容（HTTP ${response.statusCode}）。',
            kind: ApiErrorKind.format,
          );
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        String detail = text.trim();
        if (decoded is Map && decoded['error'] != null) {
          final dynamic error = decoded['error'];
          if (error is Map && error['message'] != null) {
            detail = error['message'].toString();
          } else {
            detail = error.toString();
          }
        }
        if (detail.length > 300) detail = detail.substring(0, 300);
        throw ApiException(
          '服务器报错 HTTP ${response.statusCode}${detail.isEmpty ? '' : '：$detail'}',
          kind: ApiErrorKind.http,
        );
      }
      return decoded;
    } on ApiException {
      rethrow;
    } catch (e) {
      if (cancellation?.cancelled == true) {
        throw ApiException('已取消等待。', kind: ApiErrorKind.cancelled);
      }
      if (e is TimeoutException) {
        throw ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout);
      }
      if (e is SocketException) {
        throw ApiException(
          '连接不上服务器：${e.message}。检查网络，或服务器是否开机。',
          kind: ApiErrorKind.connection,
        );
      }
      if (e is HandshakeException) {
        throw ApiException(
          '连接不上服务器：HTTPS 握手失败（${e.message}）。',
          kind: ApiErrorKind.connection,
        );
      }
      if (e is HttpException) {
        throw ApiException(
          '连接不上服务器：${e.message}。检查网络，或服务器是否开机。',
          kind: ApiErrorKind.connection,
        );
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static String _contentToText(dynamic content) {
    if (content == null) return '';
    if (content is String) return content;
    if (content is List) {
      final List<String> parts = <String>[];
      for (final dynamic item in content) {
        if (item is Map) {
          final dynamic text = item['text'] ?? item['content'];
          if (text != null) parts.add(text.toString());
        } else if (item != null) {
          parts.add(item.toString());
        }
      }
      return parts.join('\n');
    }
    return content.toString();
  }

  static Future<ChatResult> chat({
    required AppSettings settings,
    required List<Map<String, dynamic>> messages,
    ChatCancellation? cancellation,
  }) async {
    final dynamic decoded = await _requestJson(
      uri: chatUri(settings.baseUrl),
      apiKey: settings.apiKey,
      method: 'POST',
      timeout: const Duration(minutes: 10),
      cancellation: cancellation,
      body: <String, dynamic>{
        'model': settings.model,
        'messages': messages,
        'stream': false,
      },
    );
    if (decoded is! Map) {
      throw ApiException('服务器返回格式不正确。');
    }
    final dynamic choices = decoded['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw ApiException('服务器没有返回回复内容。');
    }
    final dynamic message = (choices.first as Map)['message'];
    if (message is! Map) {
      throw ApiException('服务器返回格式不正确。');
    }
    final String content = _contentToText(message['content']).trim();
    final String reasoning = _contentToText(
      message['reasoning_content'] ?? message['reasoning'],
    ).trim();
    if (content.isEmpty) {
      throw ApiException('服务器回了空内容。');
    }
    int? totalTokens;
    Map<String, dynamic>? usageMap;
    final dynamic usage = decoded['usage'];
    if (usage is Map) {
      usageMap = Map<String, dynamic>.from(usage);
      if (usage['total_tokens'] is num) {
        totalTokens = (usage['total_tokens'] as num).toInt();
      }
    }
    return ChatResult(
      content: content,
      reasoning: reasoning,
      totalTokens: totalTokens,
      usage: usageMap,
    );
  }

  static Future<ChatResult> chatStream({
    required AppSettings settings,
    required List<Map<String, dynamic>> messages,
    required ChatCancellation cancellation,
    required void Function(String content, String reasoning) onProgress,
  }) async {
    // One request id for every attempt: if the gateway ever honours
    // idempotency headers, reconnects cannot re-run tools server-side.
    final String requestId =
        'hermes-${DateTime.now().microsecondsSinceEpoch}';
    bool sawProgress = false;
    void trackedProgress(String content, String reasoning) {
      if (content.trim().isNotEmpty || reasoning.trim().isNotEmpty) {
        sawProgress = true;
      }
      onProgress(content, reasoning);
    }

    Object? lastError;
    for (int attempt = 0; attempt < 4; attempt++) {
      try {
        return await _chatStreamOnce(
          settings: settings,
          messages: messages,
          cancellation: cancellation,
          onProgress: trackedProgress,
          requestId: requestId,
        );
      } on ApiException catch (e) {
        lastError = e;
        final bool retryable =
            e.kind == ApiErrorKind.connection ||
            e.kind == ApiErrorKind.timeout;
        // Once partial content arrived the server may already have run
        // tools; do not silently resend. Surface the error with the
        // manual retry button instead.
        if (!retryable || cancellation.cancelled || sawProgress) rethrow;
        if (attempt >= 3) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 + attempt * 3));
        cancellation.throwIfCancelled();
      }
    }
    throw lastError ?? ApiException('连接不上服务器，请重试。');
  }

  static Future<ChatResult> _chatStreamOnce({
    required AppSettings settings,
    required List<Map<String, dynamic>> messages,
    required ChatCancellation cancellation,
    required void Function(String content, String reasoning) onProgress,
    String? requestId,
  }) async {
    final Uri uri = chatUri(settings.baseUrl);
    if (!uri.hasScheme || uri.host.isEmpty) {
      throw ApiException('服务器地址不完整，请到设置里检查 Base URL。');
    }
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    cancellation.attach(client);
    final DateTime deadline = DateTime.now().add(const Duration(minutes: 20));
    Duration remaining() {
      final Duration left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout);
      }
      return left;
    }

    String content = '';
    String reasoning = '';
    int? totalTokens;
    Map<String, dynamic>? usageMap;
    try {
      cancellation.throwIfCancelled();
      final HttpClientRequest request = await client
          .postUrl(uri)
          .timeout(remaining());
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      request.headers.set(HttpHeaders.connectionHeader, 'keep-alive');
      if (requestId != null) {
        request.headers.set('X-Request-Id', requestId);
        request.headers.set('Idempotency-Key', requestId);
      }
      if (settings.apiKey.trim().isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${settings.apiKey.trim()}',
        );
      }
      final List<int> bytes = utf8.encode(
        jsonEncode(<String, dynamic>{
          'model': settings.model,
          'messages': messages,
          'stream': true,
          'stream_options': <String, dynamic>{'include_usage': true},
        }),
      );
      request.headers.contentType = ContentType.json;
      request.headers.contentLength = bytes.length;
      request.add(bytes);
      final HttpClientResponse response = await request.close().timeout(
        remaining(),
      );
      final String contentType = response.headers.contentType?.mimeType ?? '';
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final String text = await response
            .transform(utf8.decoder)
            .join()
            .timeout(remaining());
        String detail = text.trim();
        try {
          final dynamic decoded = jsonDecode(text);
          if (decoded is Map && decoded['error'] != null) {
            final dynamic error = decoded['error'];
            detail = error is Map && error['message'] != null
                ? error['message'].toString()
                : error.toString();
          }
        } catch (_) {}
        final String lower = detail.toLowerCase();
        final bool streamUnsupported =
            lower.contains('stream') &&
            (response.statusCode == 400 ||
                response.statusCode == 404 ||
                response.statusCode == 405 ||
                response.statusCode == 415 ||
                response.statusCode == 501);
        if (streamUnsupported) {
          return await chat(
            settings: settings,
            messages: messages,
            cancellation: cancellation,
          );
        }
        if (detail.length > 300) detail = detail.substring(0, 300);
        throw ApiException(
          '服务器报错 HTTP ${response.statusCode}${detail.isEmpty ? '' : '：$detail'}',
          kind: ApiErrorKind.http,
        );
      }
      if (!contentType.contains('text/event-stream')) {
        final String text = await response
            .transform(utf8.decoder)
            .join()
            .timeout(remaining());
        dynamic decoded;
        try {
          decoded = jsonDecode(text);
        } on FormatException {
          throw ApiException(
            '服务器返回了看不懂的内容（HTTP ${response.statusCode}）。',
            kind: ApiErrorKind.format,
          );
        }
        if (decoded is Map) {
          final dynamic usage = decoded['usage'];
          if (usage is Map) {
            usageMap = Map<String, dynamic>.from(usage);
            if (usage['total_tokens'] is num) {
              totalTokens = (usage['total_tokens'] as num).toInt();
            }
          }
          final dynamic choices = decoded['choices'];
          if (choices is List && choices.isNotEmpty && choices.first is Map) {
            final dynamic message = (choices.first as Map)['message'];
            if (message is Map) {
              content = _contentToText(message['content']);
              reasoning = _contentToText(
                message['reasoning_content'] ?? message['reasoning'],
              );
            }
          }
        }
        if (content.trim().isEmpty) {
          throw ApiException('服务器回了空内容。', kind: ApiErrorKind.format);
        }
        onProgress(content, reasoning);
        return ChatResult(
          content: content.trim(),
          reasoning: reasoning.trim(),
          totalTokens: totalTokens,
          usage: usageMap,
        );
      }

      String pending = '';
      bool sawDone = false;
      // Idle fallback: content received but gateway keeps connection open
      // without [DONE] -> finish after 180s of silence. Long thinking
      // (tool calls, reasoning) can go quiet well past 30s; a short idle
      // timeout here was killing the connection mid-thought.
      await for (final String chunk in response
          .transform(utf8.decoder)
          .timeout(
            const Duration(seconds: 300),
            onTimeout: (EventSink<String> sink) {
              if (content.trim().isEmpty && reasoning.trim().isEmpty) {
                sink.addError(
                  ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout),
                );
              }
              sink.close();
            },
          )) {
        cancellation.throwIfCancelled();
        if (DateTime.now().isAfter(deadline)) {
          throw ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout);
        }
        pending += chunk;
        while (true) {
          final int newline = pending.indexOf('\n');
          if (newline < 0) break;
          final String line = pending.substring(0, newline).trim();
          pending = pending.substring(newline + 1);
          if (!line.startsWith('data:')) continue;
          final String data = line.substring(5).trim();
          if (data.isEmpty) continue;
          if (data == '[DONE]') {
            sawDone = true;
            break;
          }
          dynamic decoded;
          try {
            decoded = jsonDecode(data);
          } on FormatException {
            continue;
          }
          if (decoded is! Map) continue;
          final dynamic usage = decoded['usage'];
          if (usage is Map) {
            usageMap = Map<String, dynamic>.from(usage);
            if (usage['total_tokens'] is num) {
              totalTokens = (usage['total_tokens'] as num).toInt();
            }
          }
          final dynamic choices = decoded['choices'];
          if (choices is List && choices.isNotEmpty && choices.first is Map) {
            final dynamic delta =
                (choices.first as Map)['delta'] ??
                (choices.first as Map)['message'];
            if (delta is Map) {
              final String contentDelta = _contentToText(delta['content']);
              final String reasoningDelta = _contentToText(
                delta['reasoning_content'] ?? delta['reasoning'],
              );
              if (contentDelta.isNotEmpty) content += contentDelta;
              if (reasoningDelta.isNotEmpty) reasoning += reasoningDelta;
              if (contentDelta.isNotEmpty || reasoningDelta.isNotEmpty) {
                onProgress(content, reasoning);
              }
            }
          }
        }
        if (sawDone) break;
      }
      cancellation.throwIfCancelled();
      if (content.trim().isEmpty) {
        throw ApiException('服务器回了空内容。', kind: ApiErrorKind.format);
      }
      return ChatResult(
        content: content.trim(),
        reasoning: reasoning.trim(),
        totalTokens: totalTokens,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      if (cancellation.cancelled) {
        throw ApiException('已取消等待。', kind: ApiErrorKind.cancelled);
      }
      if (e is TimeoutException) {
        throw ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout);
      }
      if (e is SocketException) {
        throw ApiException(
          '连接不上服务器：${e.message}。检查网络，或服务器是否开机。',
          kind: ApiErrorKind.connection,
        );
      }
      if (e is HandshakeException) {
        throw ApiException(
          '连接不上服务器：HTTPS 握手失败（${e.message}）。',
          kind: ApiErrorKind.connection,
        );
      }
      if (e is HttpException) {
        throw ApiException(
          '连接不上服务器：${e.message}。检查网络，或服务器是否开机。',
          kind: ApiErrorKind.connection,
        );
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }


  // ---- Persistent server jobs -------------------------------------------
  // The request runs on the server to completion even if the app is
  // killed; the app only polls. This replaces the fragile long-lived
  // stream (connection aborts on long tasks) and lets a relaunch resume
  // the "thinking" state and pick up the result.
  static Uri _jobsUri(String rawBase, [String? id]) {
    String base = _trimBase(rawBase);
    if (base.endsWith('/v1/chat/completions')) {
      base = base.substring(0, base.length - '/v1/chat/completions'.length);
    } else if (base.endsWith('/v1')) {
      base = base.substring(0, base.length - '/v1'.length);
    }
    return Uri.parse('$base/jobs${id == null ? '' : '/$id'}');
  }

  static Future<(int, dynamic)> _jobRequest(
    String method,
    Uri uri, [
    Map<String, dynamic>? body,
  ]) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final HttpClientRequest request = await client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 20));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader,
          _serverFilesAuth);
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
      if (text.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(text);
        } on FormatException {
          decoded = null;
        }
      }
      return (response.statusCode, decoded);
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> cancelJob(AppSettings settings, String jobId) async {
    try {
      await _jobRequest('DELETE', _jobsUri(settings.baseUrl, jobId));
    } catch (_) {}
  }

  /// Submit (idempotent by [jobId]) then poll until done. Network drops
  /// while polling are tolerated: the job keeps running server-side.
  /// Throws [JobUnsupported] when the server has no /jobs endpoint, so
  /// the caller can fall back to the legacy stream.
  static Future<ChatResult> chatViaJob({
    required AppSettings settings,
    required List<Map<String, dynamic>> messages,
    required ChatCancellation cancellation,
    required void Function(String content, String reasoning,
            [List<String> activity, int serverUpdatedAt])
        onProgress,
    required String jobId,
    bool resumeOnly = false,
  }) async {
    final Uri jobsUri = _jobsUri(settings.baseUrl);
    if (!jobsUri.hasScheme || jobsUri.host.isEmpty) throw JobUnsupported();
    if (!resumeOnly) {
      final DateTime submitDeadline = DateTime.now().add(
        const Duration(minutes: 3),
      );
      while (true) {
        cancellation.throwIfCancelled();
        try {
          final (int code, dynamic decoded) = await _jobRequest(
            'POST',
            jobsUri,
            <String, dynamic>{
              'id': jobId,
              'model': settings.model,
              'messages': messages,
            },
          );
          if (code == 200 || code == 201) break;
          if (code == 400) {
            throw ApiException('服务器拒绝了任务（HTTP 400）。', kind: ApiErrorKind.http);
          }
          // 404/405/401/403/501: no job service on this server.
          throw JobUnsupported();
        } on JobUnsupported {
          rethrow;
        } on ApiException {
          rethrow;
        } catch (_) {
          if (DateTime.now().isAfter(submitDeadline)) {
            throw ApiException(
              '连接不上服务器。检查网络，或服务器是否开机。',
              kind: ApiErrorKind.connection,
            );
          }
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
    }
    final Uri jobUri = _jobsUri(settings.baseUrl, jobId);
    final DateTime deadline = DateTime.now().add(const Duration(minutes: 60));
    int notFoundCount = 0;
    while (true) {
      if (cancellation.cancelled) {
        unawaited(cancelJob(settings, jobId));
        throw ApiException('已取消等待。', kind: ApiErrorKind.cancelled);
      }
      if (DateTime.now().isAfter(deadline)) {
        throw ApiException('等待超时，可继续等待或重试。', kind: ApiErrorKind.timeout);
      }
      try {
        final (int code, dynamic decoded) = await _jobRequest('GET', jobUri);
        if (code == 404) {
          // Job record gone (server cleaned / never created). Give the
          // submit a brief grace period, then surface as interrupted.
          notFoundCount++;
          if (notFoundCount >= 3) {
            throw ApiException(
              '服务器上找不到这个任务，可能已被清理。',
              kind: ApiErrorKind.connection,
            );
          }
        } else if (code == 200 && decoded is Map && decoded['job'] is Map) {
          notFoundCount = 0;
          final Map<dynamic, dynamic> job = decoded['job'] as Map;
          final String content = (job['content'] ?? '').toString();
          final String reasoning = (job['reasoning'] ?? '').toString();
          final List<String> activity = job['activity'] is List
              ? (job['activity'] as List)
                  .map((dynamic e) => e is Map
                      ? '${e['time'] ?? ''} ${e['text'] ?? ''}'.trim()
                      : e.toString())
                  .where((String e) => e.isNotEmpty)
                  .toList()
              : <String>[];
          final int updatedAt = (job['updated_at'] as num?)?.toInt() ?? 0;
          onProgress(content, reasoning, activity, updatedAt);
          final String status = (job['status'] ?? '').toString();
          if (status == 'done') {
            if (content.trim().isEmpty) {
              throw ApiException('服务器回了空内容。', kind: ApiErrorKind.format);
            }
            Map<String, dynamic>? usageMap;
            int? totalTokens;
            if (job['usage'] is Map) {
              usageMap = Map<String, dynamic>.from(job['usage'] as Map);
              if (usageMap['total_tokens'] is num) {
                totalTokens = (usageMap['total_tokens'] as num).toInt();
              }
            }
            return ChatResult(
              content: content.trim(),
              reasoning: reasoning.trim(),
              totalTokens: totalTokens,
              usage: usageMap,
            );
          }
          if (status == 'error') {
            final String err = (job['error'] ?? '').toString();
            throw ApiException(
              err.isEmpty ? '服务器任务失败。' : '服务器任务失败：$err',
              kind: ApiErrorKind.http,
            );
          }
          if (status == 'cancelled') {
            throw ApiException('已取消等待。', kind: ApiErrorKind.cancelled);
          }
        }
        // Other codes / malformed: treat as transient, keep polling.
      } on ApiException {
        rethrow;
      } catch (_) {
        // Network drop while polling: job still runs server-side.
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  static Future<List<String>> fetchModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    final dynamic decoded = await _requestJson(
      uri: modelsUri(baseUrl),
      apiKey: apiKey,
      timeout: const Duration(seconds: 30),
    );
    if (decoded is! Map || decoded['data'] is! List) {
      throw ApiException('模型列表返回格式不正确。');
    }
    final List<String> ids = <String>[];
    for (final dynamic item in decoded['data'] as List) {
      if (item is Map && item['id'] != null) {
        final String id = item['id'].toString().trim();
        if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
      }
    }
    ids.sort();
    return ids;
  }

  static Future<String> fetchBalance(String apiKey) async {
    final dynamic decoded = await _requestJson(
      uri: Uri.parse('https://api.deepseek.com/user/balance'),
      apiKey: apiKey,
      timeout: const Duration(seconds: 20),
    );
    if (decoded is! Map || decoded['balance_infos'] is! List) {
      throw ApiException('余额返回格式不正确。');
    }
    final List<dynamic> infos = decoded['balance_infos'] as List<dynamic>;
    if (infos.isEmpty || infos.first is! Map) {
      throw ApiException('没有查到余额信息。');
    }
    final Map<dynamic, dynamic> info = infos.first as Map<dynamic, dynamic>;
    final String currency = (info['currency'] ?? 'CNY').toString();
    final String symbol = currency == 'CNY' ? '¥' : '$currency ';
    return '$symbol${info['total_balance'] ?? '?'}';
  }

  static String get _serverFilesAuth =>
      'Basic ${base64Encode(utf8.encode('$gFilesUser:$gFilesPass'))}';

  static String get serverFilesAuth => _serverFilesAuth;

  static Uri serverFileUri(String name) => _serverFileUri(name);

  static Future<List<ServerFile>> fetchServerFiles() async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client
          .getUrl(Uri.parse(gFilesUrl))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader, _serverFilesAuth);
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final String text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw ApiException(
          '服务器文件列表无权访问（HTTP ${response.statusCode}），请检查服务器下载口权限。',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('服务器文件列表请求失败（HTTP ${response.statusCode}）。');
      }
      final dynamic decoded = jsonDecode(text);
      dynamic rawItems = decoded;
      if (decoded is Map) {
        rawItems = decoded['items'] ?? decoded['files'] ?? decoded['entries'];
      }
      if (rawItems is! List) {
        throw ApiException('服务器文件列表返回格式不正确。');
      }
      final List<ServerFile> files = <ServerFile>[];
      for (final dynamic item in rawItems) {
        if (item is! Map) continue;
        final String name = (item['name'] ?? '').toString();
        if (name.isEmpty || name == '.' || name == '..') continue;
        final bool isDirectory =
            item['is_dir'] == true ||
            item['isDir'] == true ||
            item['type']?.toString() == 'directory';
        final String rawUrl = (item['url'] ?? '').toString();
        final Uri url = rawUrl.isEmpty
            ? Uri.parse(gFilesUrl).resolve(Uri.encodeComponent(name))
            : Uri.parse(gFilesUrl).resolve(rawUrl);
        final dynamic rawSize = item['size'];
        final int size = rawSize is num
            ? rawSize.toInt()
            : int.tryParse(rawSize?.toString() ?? '') ?? 0;
        final dynamic rawTime =
            item['mod_time'] ??
            item['modified'] ??
            item['time'] ??
            item['mtime'];
        DateTime? modified;
        if (rawTime is num) {
          final int value = rawTime.toInt();
          modified = DateTime.fromMillisecondsSinceEpoch(
            value > 100000000000 ? value : value * 1000,
          );
        } else if (rawTime != null) {
          modified = DateTime.tryParse(rawTime.toString());
        }
        files.add(
          ServerFile(
            name: name,
            url: url,
            size: size,
            modified: modified,
            isDirectory: isDirectory,
          ),
        );
      }
      files.sort((a, b) {
        if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return files;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('服务器文件列表请求超时。', kind: ApiErrorKind.timeout);
    } on SocketException catch (e) {
      throw ApiException(
        '连接不上服务器文件下载口：${e.message}',
        kind: ApiErrorKind.connection,
      );
    } on FormatException {
      throw ApiException('服务器文件列表返回了看不懂的内容。');
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<int>> downloadServerFile(ServerFile file) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client
          .getUrl(file.url)
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.authorizationHeader, _serverFilesAuth);
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 180),
      );
      final List<int> bytes = await response
          .fold<List<int>>(<int>[], (List<int> all, List<int> chunk) {
            all.addAll(chunk);
            return all;
          })
          .timeout(const Duration(minutes: 5));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('下载失败（HTTP ${response.statusCode}）。');
      }
      return bytes;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('下载超时，请重试。', kind: ApiErrorKind.timeout);
    } on SocketException catch (e) {
      throw ApiException(
        '下载时连接不上服务器：${e.message}',
        kind: ApiErrorKind.connection,
      );
    } finally {
      client.close(force: true);
    }
  }

  static Uri _serverFileUri(String name) =>
      Uri.parse(gFilesUrl).resolve(Uri.encodeComponent(name));

  static Future<void> uploadServerFile(String name, List<int> bytes) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client
          .openUrl('PUT', _serverFileUri(name))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.authorizationHeader, _serverFilesAuth);
      request.headers.contentLength = bytes.length;
      request.add(bytes);
      final HttpClientResponse response = await request.close().timeout(
        const Duration(minutes: 5),
      );
      await response.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('上传失败（HTTP ${response.statusCode}）。');
      }
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('上传超时，请重试。', kind: ApiErrorKind.timeout);
    } on SocketException catch (e) {
      throw ApiException('上传时连接不上服务器：${e.message}', kind: ApiErrorKind.connection);
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> deleteServerFile(String name) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client
          .openUrl('DELETE', _serverFileUri(name))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.authorizationHeader, _serverFilesAuth);
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      await response.drain<void>();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('删除失败（HTTP ${response.statusCode}）。');
      }
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('删除超时，请重试。', kind: ApiErrorKind.timeout);
    } on SocketException catch (e) {
      throw ApiException('删除时连接不上服务器：${e.message}', kind: ApiErrorKind.connection);
    } finally {
      client.close(force: true);
    }
  }

  static Future<double?> fetchBalanceValue(String apiKey) async {
    final dynamic decoded = await _requestJson(
      uri: Uri.parse('https://api.deepseek.com/user/balance'),
      apiKey: apiKey,
      timeout: const Duration(seconds: 20),
    );
    if (decoded is Map && decoded['balance_infos'] is List) {
      final List<dynamic> infos = decoded['balance_infos'] as List<dynamic>;
      if (infos.isNotEmpty && infos.first is Map) {
        return double.tryParse(
          (infos.first as Map)['total_balance']?.toString() ?? '',
        );
      }
    }
    return null;
  }

  static Uri _serverRootUri(String path, [String? root]) =>
      Uri.parse(root == null || root.isEmpty ? gFilesUrl : '$root/').resolve(path);

  static String basicAuth(String user, String pass) =>
      'Basic ${base64Encode(utf8.encode('$user:$pass'))}';

  static Future<dynamic> _basicJson(
    String method,
    String path, [
    Map<String, dynamic>? body,
    String? root,
    String? auth,
  ]) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client
          .openUrl(method, _serverRootUri(path, root))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader, _serverFilesAuth);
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
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('服务器请求失败（HTTP ${response.statusCode}）。');
      }
      return text.trim().isEmpty ? null : jsonDecode(text);
    } on ApiException {
      rethrow;
    } on SocketException catch (e) {
      throw ApiException('连接不上服务器：${e.message}', kind: ApiErrorKind.connection);
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<Map<String, dynamic>>> fetchTasks() async {
    final dynamic decoded = await _basicJson('GET', '/tasks');
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    if (decoded is Map && decoded['tasks'] is List) {
      for (final dynamic t in decoded['tasks'] as List) {
        if (t is Map) out.add(Map<String, dynamic>.from(t));
      }
    }
    return out;
  }

  static Future<void> saveTask(Map<String, dynamic> task) async {
    await _basicJson('POST', '/tasks', task);
  }

  static Future<void> deleteTask(String id) async {
    await _basicJson('DELETE', '/tasks/$id');
  }

  static Future<List<Map<String, dynamic>>> fetchNotifications() async {
    final dynamic decoded = await _basicJson('GET', '/notifications');
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    if (decoded is Map && decoded['notifications'] is List) {
      for (final dynamic n in decoded['notifications'] as List) {
        if (n is Map) out.add(Map<String, dynamic>.from(n));
      }
    }
    return out;
  }

  static Future<void> deleteNotification(String id) async {
    await _basicJson('DELETE', '/notifications/$id');
  }

  static Future<void> restartGateway({String? root, String? auth}) async {
    await _basicJson('POST', '/restart', <String, dynamic>{}, root, auth);
  }

  static Future<Map<String, dynamic>> fetchModelConfig(
      {String? root, String? auth}) async {
    final dynamic d = await _basicJson('GET', '/model-config', null, root, auth);
    return d is Map
        ? Map<String, dynamic>.from(d)
        : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> saveModelConfig(
      Map<String, dynamic> body, {String? root, String? auth}) async {
    final dynamic d = await _basicJson('POST', '/model-config', body, root, auth);
    return d is Map
        ? Map<String, dynamic>.from(d)
        : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> testModelConfig(
      Map<String, dynamic> body, {String? root, String? auth}) async {
    final dynamic d = await _basicJson('POST', '/model-test', body, root, auth);
    return d is Map
        ? Map<String, dynamic>.from(d)
        : <String, dynamic>{};
  }

  // Real HTTP round-trip timing. Bare TCP connect can be answered
  // instantly by a VPN/TUN local stack (fake 0ms), so measure an
  // actual HTTP request to the server root; any status = online.
  static Future<int?> pingUrl(String root) async {
    final Stopwatch sw = Stopwatch()..start();
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest req = await client
          .getUrl(Uri.parse(root.endsWith('/') ? root : '$root/'))
          .timeout(const Duration(seconds: 6));
      final HttpClientResponse resp =
          await req.close().timeout(const Duration(seconds: 6));
      await resp.drain<void>().timeout(const Duration(seconds: 6));
      sw.stop();
      return sw.elapsedMilliseconds < 1 ? 1 : sw.elapsedMilliseconds;
    } catch (_) {
      // Non-HTTP service on that port: fall back to TCP timing.
      try {
        final Uri u = Uri.parse(root);
        return await pingHost(
            u.host, u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 80));
      } catch (_) {
        return null;
      }
    } finally {
      client.close(force: true);
    }
  }

  static Future<int?> pingHost(String host, int port) async {
    final Stopwatch sw = Stopwatch()..start();
    try {
      final Socket sock = await Socket.connect(host, port,
          timeout: const Duration(seconds: 5));
      sw.stop();
      sock.destroy();
      return sw.elapsedMilliseconds;
    } catch (_) {
      return null;
    }
  }

  static Future<String> resolveIp(String host) async {
    try {
      final List<InternetAddress> addrs = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      return addrs.isEmpty ? host : addrs.first.address;
    } catch (_) {
      return host;
    }
  }

  static Future<String> ipGeo(String ip) async {
    try {
      final HttpClient client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      final HttpClientRequest req = await client
          .getUrl(Uri.parse('https://ipwho.is/$ip?lang=zh-CN'))
          .timeout(const Duration(seconds: 8));
      final HttpClientResponse resp =
          await req.close().timeout(const Duration(seconds: 8));
      final String text = await resp.transform(utf8.decoder).join();
      client.close(force: true);
      final dynamic d = jsonDecode(text);
      if (d is Map && d['success'] == true) {
        return <String>[
          (d['country'] ?? '').toString(),
          (d['region'] ?? '').toString(),
          (d['city'] ?? '').toString(),
          ((d['connection'] as Map?)?['isp'] ?? '').toString(),
        ].where((String e) => e.isNotEmpty).join(' · ');
      }
    } catch (_) {}
    return '归属地查询失败';
  }

  static Future<Map<String, dynamic>> fetchServerStatus({String? root, String? auth}) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final Uri uri = _serverRootUri('/status', root);
      final HttpClientRequest request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 20));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.authorizationHeader,
          auth == null || auth.isEmpty ? _serverFilesAuth : auth);
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final String text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('拉不到服务器状态（HTTP ${response.statusCode}）。');
      }
      final dynamic decoded = jsonDecode(text);
      if (decoded is! Map) throw ApiException('服务器返回了看不懂的内容。');
      return Map<String, dynamic>.from(decoded);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('拉服务器状态超时。', kind: ApiErrorKind.timeout);
    } on SocketException catch (e) {
      throw ApiException('连接不上服务器：${e.message}', kind: ApiErrorKind.connection);
    } on FormatException {
      throw ApiException('服务器返回了看不懂的内容。');
    } finally {
      client.close(force: true);
    }
  }
}

class ServerFile {
  ServerFile({
    required this.name,
    required this.url,
    required this.size,
    required this.modified,
    required this.isDirectory,
  });

  final String name;
  final Uri url;
  final int size;
  final DateTime? modified;
  final bool isDirectory;
}

class StoredFile {
  StoredFile({required this.file, required this.size, required this.modified});
  final File file;
  final int size;
  final DateTime modified;
  String get name => file.uri.pathSegments.last;
}

class FileLibrary {
  static Future<Directory> directory() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${docs.path}/files');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<List<StoredFile>> list() async {
    final Directory dir = await directory();
    final List<StoredFile> result = <StoredFile>[];
    await for (final FileSystemEntity entity in dir.list(followLinks: false)) {
      if (entity is File) {
        final FileStat stat = await entity.stat();
        result.add(
          StoredFile(file: entity, size: stat.size, modified: stat.modified),
        );
      }
    }
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  static String sanitizeName(String raw, {bool addTxtIfNoExtension = false}) {
    String name = raw.trim().replaceAll(RegExp(r'[/\\]'), '_');
    if (name.isEmpty) name = '未命名';
    if (addTxtIfNoExtension && !name.contains('.')) {
      name = '$name.txt';
    }
    return name;
  }

  static Future<File> uniqueFile(String rawName) async {
    final Directory dir = await directory();
    final String name = sanitizeName(rawName);
    File candidate = File('${dir.path}/$name');
    if (!await candidate.exists()) return candidate;
    final int dot = name.lastIndexOf('.');
    final String stem = dot > 0 ? name.substring(0, dot) : name;
    final String ext = dot > 0 ? name.substring(dot) : '';
    int index = 1;
    while (await candidate.exists()) {
      candidate = File('${dir.path}/$stem ($index)$ext');
      index++;
    }
    return candidate;
  }

  static Future<File> saveText(String name, String content) async {
    final Directory dir = await directory();
    final File file = File('${dir.path}/${sanitizeName(name)}');
    await file.writeAsString(content, encoding: utf8, flush: true);
    return file;
  }

  static Future<File> saveReply(String content) async {
    final DateTime now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final String name =
        'hermes-${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}.md';
    final File file = await uniqueFile(name);
    await file.writeAsString(content, encoding: utf8, flush: true);
    return file;
  }

  static Future<File> importBytes(String name, List<int> bytes) async {
    final File file = await uniqueFile(name);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<String> readText(File file) async {
    final List<int> bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }
}

class _RequestState {
  _RequestState(this.cancellation, {DateTime? startedAt, this.jobId = ''})
    : startedAt = startedAt ?? DateTime.now();

  final ChatCancellation cancellation;
  final DateTime startedAt;
  final String jobId;
  bool hasContent = false;
  List<String> activity = <String>[]; // 服务器实时动作记录（带时间）
  int serverUpdatedAt = 0; // 服务器最后有动静的时刻（epoch 秒）
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.dark, required this.onToggleDark});

  final bool dark;
  final Future<void> Function() onToggleDark;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  AppSettings _settings = AppSettings.defaults();
  bool _loading = true;
  int _tab = 0;
  bool _portalWeb = false; // 入口网页全屏模式：隐藏顶栏
  String _status = '';
  List<Conversation> _conversations = <Conversation>[];
  String _currentConversationId = '';
  // In-flight requests keyed by conversation id: each conversation has
  // its own sending/streaming state, switching or creating a side chat
  // never inherits another conversation's "thinking" state.
  final Map<String, _RequestState> _requests = <String, _RequestState>{};
  Timer? _waitTimer;

  bool get _busy => _requests.containsKey(_currentConversationId);
  _RequestState? get _currentRequest => _requests[_currentConversationId];
  DateTime _lastPersistAt = DateTime.fromMillisecondsSinceEpoch(0);

  Conversation get _conversation {
    for (final Conversation c in _conversations) {
      if (c.id == _currentConversationId) return c;
    }
    if (_conversations.isEmpty) {
      final Conversation fresh = Conversation.fresh();
      _conversations = <Conversation>[fresh];
      _currentConversationId = fresh.id;
      return fresh;
    }
    _currentConversationId = _conversations.first.id;
    return _conversations.first;
  }

  List<ChatMessage> get _displayMessages => _conversation.displayMessages;
  List<Map<String, String>> get _apiMessages => _conversation.apiMessages;
  int get _usedTokens => _conversation.usedTokens;
  String get _lastFailedText => _conversation.lastFailedText;
  List<Conversation> get _sortedConversations {
    final List<Conversation> list = List<Conversation>.from(_conversations);
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  final TextEditingController _inputController = TextEditingController();
  final List<_PendingImage> _pendingImages = <_PendingImage>[];
  final ScrollController _chatScrollController = ScrollController();
  List<StoredFile> _files = <StoredFile>[];
  String _fileQuery = '';
  bool _filesLoading = false;
  List<ServerFile> _serverFiles = <ServerFile>[];
  bool _serverFilesLoading = false;
  String _serverFilesError = '';
  final Set<String> _downloadingServerFiles = <String>{};
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false;
  DateTime _drawerClosedAt = DateTime.fromMillisecondsSinceEpoch(0);
  List<String> _quickCommands = <String>['查服务器状态', '帮我做个PPT', '今日新闻'];
  bool _autoSpeak = false;
  double? _balanceValue;
  double _balanceThreshold = 5;
  bool _listening = false;
  bool _voiceCall = false;
  bool _liveActivityExpanded = false; // 实时执行记录默认折叠
  String _speechStatus = '';
  StreamSubscription<dynamic>? _speechSub;
  Timer? _notifTimer;
  bool _pollingNotifs = false;
  bool _showJumpToBottom = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chatScrollController.addListener(_onChatScroll);
    _initialize();
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    _notifTimer?.cancel();
    _speechSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _inputController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  @override
  bool _appResumed = true;
  DateTime _lastBalanceAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (_appResumed) {
      // 余额 5 分钟内不重复查，省电省流量。
      if (DateTime.now().difference(_lastBalanceAt) >
          const Duration(minutes: 5)) {
        unawaited(_refreshBalance());
      }
      unawaited(_pollNotifications());
    }
  }

  Future<void> _initialize() async {
    try {
      final AppSettings settings = await AppSettings.load();
      final loaded = await ConversationStore.load();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _conversations = loaded.conversations;
        _currentConversationId = loaded.currentId;
        _loading = false;
      });
    } catch (_) {
      // Corrupt local data must never block startup.
      if (!mounted) return;
      setState(() => _loading = false);
    }
    final SharedPreferences sp = await SharedPreferences.getInstance();
    if (!(sp.getBool('setup_done') ?? false) &&
        (sp.getString('base_url') ?? '').isEmpty &&
        mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SetupWizardPage(
            onDone: () => Navigator.of(context).pop(),
          ),
        ),
      );
      _settings = await AppSettings.load();
      if (mounted) setState(() {});
    }
    unawaited(_restorePendingJobs());
    unawaited(_refreshFiles());
    unawaited(_refreshServerFiles());
    unawaited(_refreshBalance());
    unawaited(_loadLocalPrefs());
    // Non-critical: defer notification/WorkManager setup well past the
    // first frames so a failure there can never look like a launch crash.
    unawaited(
      Future<void>.delayed(const Duration(seconds: 3), _setupNotifications),
    );
    unawaited(_pollNotifications());
    _notifTimer = Timer.periodic(
      const Duration(seconds: 600),
      (_) => unawaited(_pollNotifications()),
    );
    _listenSpeechEvents();
    _scrollChatToBottom(force: true);
  }

  Future<void> _persistConversations({bool force = false}) async {
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastPersistAt) < const Duration(seconds: 2)) {
      return;
    }
    _lastPersistAt = now;
    try {
      await ConversationStore.save(_conversations, _currentConversationId);
    } catch (_) {}
  }

  String get _balanceKey {
    if (gProvider != 'DeepSeek') return '';
    if (_settings.baseUrl.contains('api.deepseek.com')) {
      return _settings.apiKey.trim();
    }
    return _settings.deepSeekKey.trim();
  }

  Future<void> _refreshBalance() async {
    final String key = _balanceKey;
    if (key.isEmpty) return;
    _lastBalanceAt = DateTime.now();
    try {
      final double? value = await ApiClient.fetchBalanceValue(key);
      if (mounted) setState(() => _balanceValue = value);
      if (value != null && value < 5) unawaited(_warnLowBalance(value));
    } catch (_) {}
  }

  Future<void> _loadLocalPrefs() async {
    try {
      await _loadLocalPrefsInner();
    } catch (_) {}
  }

  Future<void> _loadLocalPrefsInner() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String>? quick = prefs.getStringList('quick_commands');
    if (!mounted) return;
    setState(() {
      if (quick != null && quick.isNotEmpty) _quickCommands = quick;
      _autoSpeak = prefs.getBool('auto_speak') ?? false;
      _balanceThreshold = prefs.getDouble('balance_threshold') ?? 5;
    });
  }

  Future<void> _saveQuickCommands() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('quick_commands', _quickCommands);
  }

  static const MethodChannel _notifyChannel = MethodChannel('hermes/notify');

  Future<void> _setupNotifications() async {
    try {
      await _notifyChannel.invokeMethod<bool>('setup', <String, String>{
        'base': _settings.baseUrl,
        'user': gFilesUser,
        'pass': gFilesPass,
      });
    } catch (_) {}
  }

  Future<void> _showSystemNotification(String title, String body) async {
    try {
      await _notifyChannel.invokeMethod<bool>('show', <String, dynamic>{
        'id': DateTime.now().millisecondsSinceEpoch ~/ 1000 % 100000,
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }

  Future<void> _warnLowBalance(double value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final DateTime now = DateTime.now();
    final String today = '${now.year}-${now.month}-${now.day}';
    if (prefs.getString('balance_warned_date') == today) return;
    await prefs.setString('balance_warned_date', today);
    await _showSystemNotification(
      'Hermes 余额不足',
      'DeepSeek 余额只剩 ¥${value.toStringAsFixed(2)}，记得充值。',
    );
  }

  /// Consume finished scheduled-task results into the current conversation.
  Future<void> _pollNotifications() async {
    if (_pollingNotifs || _loading || !_appResumed) return;
    _pollingNotifs = true;
    try {
      final List<Map<String, dynamic>> notifs =
          await ApiClient.fetchNotifications();
      if (notifs.isEmpty || !mounted) return;
      final Conversation conversation = _conversation;
      for (final Map<String, dynamic> n in notifs) {
        final String body = (n['body'] ?? '').toString();
        final String task = (n['task_content'] ?? '').toString();
        setState(() {
          conversation.displayMessages.add(
            ChatMessage(
              role: 'assistant',
              content: '【定时任务】$task\n\n$body',
            ),
          );
          conversation.apiMessages.add(<String, String>{
            'role': 'assistant',
            'content': '【定时任务】$task\n\n$body',
          });
          conversation.touch();
        });
        await ApiClient.deleteNotification((n['id'] ?? '').toString());
      }
      await _persistConversations(force: true);
      _scrollChatToBottom();
      _showSnack('定时任务结果已到，在对话里查看');
    } catch (_) {
      // Offline or server down: retry next cycle silently.
    } finally {
      _pollingNotifs = false;
    }
  }

  static const MethodChannel _speechChannel = MethodChannel('hermes/speech');
  static const EventChannel _speechEvents = EventChannel(
    'hermes/speech_events',
  );

  void _listenSpeechEvents() {
    _speechSub?.cancel();
    _speechSub = _speechEvents.receiveBroadcastStream().listen(
      (dynamic event) {
        if (!mounted || event is! Map) return;
        final String type = (event['type'] ?? '').toString();
        final String text = (event['text'] ?? '').toString();
        switch (type) {
          case 'waiting_permission':
            setState(() => _speechStatus = '等待麦克风权限…');
            break;
          case 'ready':
            setState(() {
              _listening = true;
              _speechStatus = '正在听…再点麦克风结束';
            });
            break;
          case 'speaking':
            setState(() => _speechStatus = '正在听…再点麦克风结束');
            break;
          case 'partial':
            setState(() {
              _speechStatus = '识别中：$text';
              _inputController.text = text;
              _inputController.selection = TextSelection.collapsed(
                offset: text.length,
              );
            });
            break;
          case 'processing':
            setState(() => _speechStatus = '识别中…');
            break;
          case 'final':
            setState(() {
              _listening = false;
              _speechStatus = _voiceCall ? '通话中…' : '';
              if (text.trim().isNotEmpty) {
                _inputController.text = text.trim();
                _inputController.selection = TextSelection.collapsed(
                  offset: _inputController.text.length,
                );
              }
            });
            if (_voiceCall && text.trim().isNotEmpty && !_busy) {
              _inputController.clear();
              unawaited(_sendUserText(text.trim()));
            } else if (_voiceCall && text.trim().isEmpty) {
              unawaited(Future<void>.delayed(
                  const Duration(milliseconds: 600), _startSpeech));
            }
            break;
          case 'error':
            setState(() {
              _listening = false;
              _speechStatus = '';
            });
            if (text.isNotEmpty) _showSnack(text);
            break;
        }
      },
      onError: (_) {},
    );
  }

  Future<void> _startSpeech() async {
    if (_busy) return;
    try {
      final bool? available = await _speechChannel.invokeMethod<bool>(
        'available',
      );
      if (available != true) {
        _showSnack('这台手机没有可用的语音识别服务，无法语音输入。');
        return;
      }
      setState(() {
        _listening = true;
        _speechStatus = '正在启动识别…';
      });
      await _speechChannel.invokeMethod<bool>('start');
    } catch (e) {
      setState(() {
        _listening = false;
        _speechStatus = '';
      });
      _showSnack('语音输入启动失败：$e');
    }
  }

  Future<void> _stopSpeech() async {
    try {
      await _speechChannel.invokeMethod<bool>('stop');
    } catch (_) {}
  }

  int get _contextLimit {
    final String model = _settings.model.toLowerCase();
    if (model.contains('claude')) return 200000;
    if (model.contains('gemini') ||
        model.contains('deepseek') ||
        model.contains('hermes')) {
      return 1000000;
    }
    return 128000;
  }

  int get _effectiveUsedTokens {
    if (_usedTokens > 0) return _usedTokens;
    int estimate = 0;
    for (final Map<String, String> message in _apiMessages) {
      estimate += ((message['content'] ?? '').runes.length * 0.9).round() + 8;
    }
    return estimate;
  }

  double get _contextRatio {
    final int limit = _contextLimit;
    if (limit <= 0) return 0;
    return (_effectiveUsedTokens / limit).clamp(0.0, 1.0).toDouble();
  }

  bool get _nearBottom {
    if (!_chatScrollController.hasClients) return true;
    final ScrollPosition pos = _chatScrollController.position;
    return pos.maxScrollExtent - pos.pixels < 160;
  }

  void _scrollChatToBottom({bool force = false}) {
    if (!force && !_nearBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_chatScrollController.hasClients) return;
      _chatScrollController.jumpTo(
        _chatScrollController.position.maxScrollExtent,
      );
    });
  }

  void _onChatScroll() {
    if (!_chatScrollController.hasClients) return;
    final ScrollPosition pos = _chatScrollController.position;
    final bool show = pos.maxScrollExtent - pos.pixels > 240;
    if (show != _showJumpToBottom && mounted) {
      setState(() => _showJumpToBottom = show);
    }
  }

  void _jumpToBottom() {
    if (!_chatScrollController.hasClients) return;
    _chatScrollController.animateTo(
      _chatScrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );
  }

  Future<void> _copyText(String text, {String message = '已复制'}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _status = message);
    _showSnack(message);
  }

  static const MethodChannel _ttsChannel = MethodChannel('hermes/tts');
  bool _speaking = false;

  Future<void> _stopTts() async {
    _speaking = false;
    try {
      await _ttsChannel.invokeMethod<bool>('stop');
    } catch (_) {}
  }

  Future<void> _speak(String text, {bool toggle = false}) async {
    if (toggle && _speaking) {
      await _stopTts();
      _showSnack('已停止朗读');
      return;
    }
    final String clean = text
        .replaceAll(RegExp(r'[*#`>]'), '')
        .trim();
    if (clean.isEmpty) return;
    try {
      await _stopTts();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool? ok = await _ttsChannel.invokeMethod<bool>('speak', <String, dynamic>{
        'text': clean.length > 2000 ? clean.substring(0, 2000) : clean,
        'rate': prefs.getDouble('tts_rate') ?? 1.0,
        'pitch': prefs.getDouble('tts_pitch') ?? 1.0,
        'lang': prefs.getString('app_lang') ?? 'zh',
      });
      _speaking = ok == true;
      _showSnack(ok == true ? '朗读中…点朗读按钮可停止' : '这台设备没有可用语音引擎，无法朗读');
    } catch (_) {
      _showSnack('这台设备没有可用语音引擎，无法朗读');
    }
  }

  Future<void> _saveReply(String text) async {
    try {
      final File file = await FileLibrary.saveReply(text);
      await _refreshFiles();
      if (!mounted) return;
      final String name = file.uri.pathSegments.last;
      setState(() => _status = '已存入文件库：$name');
      _showSnack('已存入文件库：$name');
    } catch (e) {
      _showSnack('存入文件库失败：$e');
    }
  }

  void _newConversation() {
    final Conversation fresh = Conversation.fresh();
    setState(() {
      _conversations.add(fresh);
      _currentConversationId = fresh.id;
      _status = '已新建旁聊';
      _tab = 0;
    });
    unawaited(_persistConversations(force: true));
    _scrollChatToBottom(force: true);
  }

  void _switchConversation(Conversation conversation) {
    setState(() {
      _currentConversationId = conversation.id;
      _tab = 0;
      _status = '';
    });
    unawaited(_persistConversations(force: true));
    _scrollChatToBottom(force: true);
  }

  Future<void> _renameConversation(Conversation conversation) async {
    final TextEditingController controller = TextEditingController(
      text: conversation.title,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('改名'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '对话标题'),
          onSubmitted: (String value) => Navigator.of(context).pop(value),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.trim().isEmpty || !mounted) return;
    setState(() {
      conversation.customTitle = result.trim();
      conversation.touch();
    });
    await _persistConversations(force: true);
  }

  Future<void> _deleteConversation(Conversation conversation) async {
    if (_requests.containsKey(conversation.id)) {
      _showSnack('这个对话正在等回复，先取消再删除。');
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('删除对话'),
        content: Text('确定删除「${conversation.title}」吗？本地记录会一并删除。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _conversations.removeWhere((c) => c.id == conversation.id);
      if (_conversations.isEmpty) {
        final Conversation fresh = Conversation.fresh();
        _conversations.add(fresh);
        _currentConversationId = fresh.id;
      } else if (_currentConversationId == conversation.id) {
        _currentConversationId = _sortedConversations.first.id;
      }
      _tab = 0;
    });
    await _persistConversations(force: true);
    _scrollChatToBottom();
  }

  Future<void> _showConversationMenu(Conversation conversation) async {
    final String? action = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('改名'),
              onTap: () => Navigator.of(context).pop('rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('删除'),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') await _renameConversation(conversation);
    if (action == 'delete') await _deleteConversation(conversation);
  }

  String _formatConversationTime(DateTime time) {
    final DateTime now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    if (time.year == now.year &&
        time.month == now.month &&
        time.day == now.day) {
      return '${two(time.hour)}:${two(time.minute)}';
    }
    if (time.year == now.year) {
      return '${time.month}-${time.day} ${two(time.hour)}:${two(time.minute)}';
    }
    return '${time.year}-${time.month}-${time.day}';
  }

  void _recordUsage(Conversation conversation, ChatResult result) {
    final Map<String, dynamic>? usage = result.usage;
    if (result.totalTokens != null) {
      conversation.usedTokens = result.totalTokens!;
    }
    if (usage == null) return;
    conversation.lastUsage = usage;
    conversation.usageRequests += 1;
    conversation.usagePrompt += (usage['prompt_tokens'] as num?)?.toInt() ?? 0;
    conversation.usageCompletion +=
        (usage['completion_tokens'] as num?)?.toInt() ?? 0;
    final int cached = cachedTokensOf(usage);
    if (cached >= 0) {
      conversation.usageCachedKnown = true;
      conversation.usageCached += cached;
    }
  }

  /// At 85% of the context limit, fold old messages into an extractive
  /// summary, keeping the most recent 6 api messages.
  bool _maybeCompact(Conversation conversation) {
    final int limit = _contextLimit;
    final int used = conversation.usedTokens > 0
        ? conversation.usedTokens
        : _effectiveUsedTokens;
    if (used < limit * 0.85 || conversation.apiMessages.length <= 8) {
      return false;
    }
    const int keep = 6;
    final List<Map<String, String>> old = conversation.apiMessages.sublist(
      0,
      conversation.apiMessages.length - keep,
    );
    final StringBuffer summary = StringBuffer('【上下文摘要】此前对话要点：\n');
    for (final Map<String, String> m in old) {
      String text = (m['content'] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.runes.length > 200) {
        text = '${String.fromCharCodes(text.runes.take(200))}…';
      }
      summary.writeln('${m['role'] == 'user' ? '用户' : '助手'}：$text');
    }
    conversation.apiMessages
      ..removeRange(0, conversation.apiMessages.length - keep)
      ..insertAll(0, <Map<String, String>>[
        <String, String>{'role': 'user', 'content': summary.toString()},
        <String, String>{
          'role': 'assistant',
          'content': '好的，我已了解此前对话的要点，继续吧。',
        },
      ]);
    conversation.usedTokens = 0;
    conversation.displayMessages.add(
      ChatMessage(
        role: 'assistant',
        content: '上下文接近上限，已自动压缩旧消息为摘要（保留最近 $keep 条）。',
      ),
    );
    _status = '上下文接近上限，已自动压缩';
    return true;
  }

  Future<void> _sendFromInput() async {
    if (_busy) return;
    final String text = _inputController.text.trim();
    if (_pendingImages.isNotEmpty) {
      await _sendPendingImages(text);
      return;
    }
    if (text.isEmpty) return;
    _inputController.clear();
    await _sendUserText(text);
  }

  Future<void> _sendUserText(String text) async {
    if (_busy) return;
    final Conversation conversation = _conversation;
    setState(() {
      _tab = 0;
      conversation.displayMessages.add(
        ChatMessage(role: 'user', content: text),
      );
      conversation.apiMessages.add(<String, String>{
        'role': 'user',
        'content': text,
      });
      conversation.touch();
    });
    await _persistConversations(force: true);
    _scrollChatToBottom(force: true);
    await _requestReply(conversation, text);
  }

  Future<void> _retryLast() async {
    if (_busy || _lastFailedText.isEmpty) return;
    await _requestReply(_conversation, _lastFailedText);
  }

  String get _waitStatus {
    final _RequestState? request = _currentRequest;
    if (request == null) return '';
    final int seconds = DateTime.now().difference(request.startedAt).inSeconds;
    final String current = request.activity.isEmpty
        ? ''
        : request.activity.last.replaceFirst(RegExp(r'^\d{2}:\d{2}:\d{2} '), '');
    final int idle = request.serverUpdatedAt > 0
        ? DateTime.now().millisecondsSinceEpoch ~/ 1000 - request.serverUpdatedAt
        : -1;
    final String alive = idle >= 0 && idle < 3600 ? ' · 服务器 $idle 秒前有动静' : '';
    if (current.isNotEmpty) {
      return '正在执行：$current · 已等待 $seconds 秒$alive（可取消）';
    }
    return request.hasContent
        ? '正在回复… 已等待 $seconds 秒$alive（可取消）'
        : '正在思考… 已等待 $seconds 秒$alive（可取消）';
  }

  void _ensureWaitTimer() {
    _waitTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
      if (_requests.isEmpty) {
        _waitTimer?.cancel();
        _waitTimer = null;
        return;
      }
      if (mounted && _busy && _appResumed) setState(() {});
    });
  }

  void _cancelActiveRequest() {
    final _RequestState? req = _currentRequest;
    if (req != null && req.jobId.isNotEmpty) {
      unawaited(ApiClient.cancelJob(_settings, req.jobId));
    }
    req?.cancellation.cancel();
    if (mounted) setState(() => _status = '正在取消…');
  }

  // Pending server jobs survive an app kill: recorded before sending,
  // cleared when the reply lands. On relaunch we re-attach and resume
  // the thinking state until the server result arrives.
  Future<void> _savePendingJob(
    String jobId,
    String conversationId,
    String userText,
  ) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<dynamic> list =
          jsonDecode(prefs.getString('pending_jobs') ?? '[]') as List<dynamic>;
      list.removeWhere(
        (dynamic e) => e is Map && e['conversationId'] == conversationId,
      );
      list.add(<String, dynamic>{
        'jobId': jobId,
        'conversationId': conversationId,
        'userText': userText,
        'startedAt': DateTime.now().millisecondsSinceEpoch,
      });
      await prefs.setString('pending_jobs', jsonEncode(list));
    } catch (_) {}
  }

  Future<void> _clearPendingJob(String jobId) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<dynamic> list =
          jsonDecode(prefs.getString('pending_jobs') ?? '[]') as List<dynamic>;
      list.removeWhere((dynamic e) => e is Map && e['jobId'] == jobId);
      await prefs.setString('pending_jobs', jsonEncode(list));
    } catch (_) {}
  }

  Future<void> _restorePendingJobs() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<dynamic> list =
          jsonDecode(prefs.getString('pending_jobs') ?? '[]') as List<dynamic>;
      for (final dynamic e in list) {
        if (e is! Map) continue;
        final String jobId = (e['jobId'] ?? '').toString();
        final String convId = (e['conversationId'] ?? '').toString();
        final String userText = (e['userText'] ?? '').toString();
        if (jobId.isEmpty || convId.isEmpty) continue;
        Conversation? conversation;
        for (final Conversation c in _conversations) {
          if (c.id == convId) conversation = c;
        }
        if (conversation == null) {
          await _clearPendingJob(jobId);
          continue;
        }
        final int startedMs = (e['startedAt'] as num?)?.toInt() ?? 0;
        unawaited(
          _requestReply(
            conversation,
            userText,
            resumeJobId: jobId,
            resumeStartedAt: startedMs > 0
                ? DateTime.fromMillisecondsSinceEpoch(startedMs)
                : null,
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _requestReply(
    Conversation conversation,
    String userText, {
    List<Map<String, dynamic>>? overrideMessages,
    String? resumeJobId,
    DateTime? resumeStartedAt,
  }) async {
    if (_requests.containsKey(conversation.id)) return;
    // Single source of truth: chat always uses the same saved
    // base_url the server page shows as current.
    if (resumeJobId == null) _settings = await AppSettings.load();
    final ChatCancellation cancellation = ChatCancellation();
    final String jobId =
        resumeJobId ??
        'job-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}';
    final _RequestState request = _RequestState(
      cancellation,
      startedAt: resumeStartedAt,
      jobId: jobId,
    );
    // Resuming after relaunch: reuse the persisted streaming placeholder
    // instead of adding a second empty bubble.
    ChatMessage? existing;
    if (resumeJobId != null &&
        conversation.displayMessages.isNotEmpty &&
        conversation.displayMessages.last.role == 'assistant' &&
        conversation.displayMessages.last.isStreaming) {
      existing = conversation.displayMessages.last;
    }
    final ChatMessage placeholder =
        existing ??
        ChatMessage(role: 'assistant', content: '', isStreaming: true);
    setState(() {
      _requests[conversation.id] = request;
      if (_currentConversationId == conversation.id) _status = '';
      conversation.lastFailedText = userText;
      if (existing == null) conversation.displayMessages.add(placeholder);
      conversation.touch();
    });
    if (resumeJobId == null) {
      await _savePendingJob(jobId, conversation.id, userText);
    }
    // 前台服务低功耗保活+轮询：后台完成时发系统通知。
    unawaited(
      _notifyChannel.invokeMethod<bool>('startJobWatch', <String, String>{
        'base': _settings.baseUrl,
        'user': gFilesUser,
        'pass': gFilesPass,
        'jobId': jobId,
      }).catchError((_) => false),
    );
    _maybeCompact(conversation);
    _ensureWaitTimer();
    _scrollChatToBottom(force: true);
    void onProgress(String content, String reasoning,
        [List<String> activity = const <String>[], int serverUpdatedAt = 0]) {
          placeholder.content = content;
          placeholder.reasoning = reasoning;
          if (activity.isNotEmpty) {
            request.activity = activity;
            placeholder.activity = activity;
          }
          if (serverUpdatedAt > 0) request.serverUpdatedAt = serverUpdatedAt;
          request.hasContent = content.trim().isNotEmpty;
          if (mounted &&
              _appResumed &&
              _currentConversationId == conversation.id) {
            setState(() {});
            // 回复不跟随滚动：停在回复最上方，用户自己往下看，
            // 右下角箭头直达底部。
          }
          unawaited(_persistConversations());
    }

    try {
      final List<Map<String, dynamic>> apiMessages =
          overrideMessages ??
          conversation.apiMessages
              .map((Map<String, String> m) => Map<String, dynamic>.from(m))
              .toList();
      ChatResult result;
      try {
        result = await ApiClient.chatViaJob(
          settings: _settings,
          messages: apiMessages,
          cancellation: cancellation,
          onProgress: onProgress,
          jobId: jobId,
          resumeOnly: resumeJobId != null,
        );
      } on JobUnsupported {
        if (resumeJobId != null) rethrow;
        result = await ApiClient.chatStream(
          settings: _settings,
          messages: apiMessages,
          cancellation: cancellation,
          onProgress: onProgress,
        );
      }
      if (!mounted) return;
      setState(() {
        placeholder.content = result.content;
        placeholder.reasoning = result.reasoning;
        placeholder.isStreaming = false;
        conversation.apiMessages.add(<String, String>{
          'role': 'assistant',
          'content': result.content,
        });
        _recordUsage(conversation, result);
        conversation.touch();
        if (_currentConversationId == conversation.id) _status = '';
      });
      _maybeCompact(conversation);
      await _persistConversations(force: true);
      unawaited(_refreshBalance());
      // App 不在前台（或不在这个对话）时，回复完成必弹系统通知；
      // 前台服务 JobWatch 是另一道保险，两边 id 不同可能各弹一条，
      // 以这里为准时 JobWatch 只在进程被杀/Dart 停摆时补位。
      if (!_appResumed || _currentConversationId != conversation.id) {
        final String preview = result.content.trim();
        unawaited(_showSystemNotification(
          '神 · Hermes 回复完成',
          preview.isEmpty ? '回复已完成，点开查看' : preview,
        ));
      }
      if (_voiceCall && _currentConversationId == conversation.id) {
        unawaited(_speak(result.content));
        final int secs = (result.content.length / 4).ceil().clamp(2, 60);
        unawaited(Future<void>.delayed(Duration(seconds: secs), () {
          if (_voiceCall && !_busy && mounted) unawaited(_startSpeech());
        }));
      } else if (_autoSpeak && _currentConversationId == conversation.id) {
        unawaited(_speak(result.content));
      }
    } catch (e) {
      if (!mounted) return;
      final ApiException? apiError = e is ApiException ? e : null;
      final String message = apiError?.message ?? '发送失败：$e';
      final bool cancelled = apiError?.kind == ApiErrorKind.cancelled;
      setState(() {
        placeholder.isStreaming = false;
        if (placeholder.content.trim().isEmpty &&
            placeholder.reasoning.trim().isEmpty) {
          conversation.displayMessages.remove(placeholder);
        } else if (placeholder.content.trim().isEmpty) {
          placeholder.content = '（思考中断，未收到正文）';
        }
        if (!cancelled || placeholder.content.trim().isNotEmpty) {
          conversation.displayMessages.add(
            ChatMessage(
              role: 'assistant',
              content: cancelled ? message : '$message\n\n点下方「重试上一条」可重新发送。',
              isError: true,
              canRetry: !cancelled,
            ),
          );
        }
        conversation.touch();
        if (_currentConversationId == conversation.id) {
          _status = cancelled ? '已取消' : '发送失败';
        }
      });
      await _persistConversations(force: true);
    } finally {
      unawaited(
        _notifyChannel
            .invokeMethod<bool>('stopJobWatch')
            .catchError((_) => false),
      );
      unawaited(_clearPendingJob(jobId));
      _requests.remove(conversation.id);
      if (_requests.isEmpty) {
        _waitTimer?.cancel();
        _waitTimer = null;
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _refreshFiles() async {
    if (_filesLoading) return;
    _filesLoading = true;
    try {
      final List<StoredFile> files = await FileLibrary.list();
      if (mounted) setState(() => _files = files);
    } catch (e) {
      if (mounted) _showSnack('读取文件库失败：$e');
    } finally {
      _filesLoading = false;
    }
  }

  Future<void> _refreshServerFiles() async {
    if (_serverFilesLoading) return;
    if (mounted) {
      setState(() {
        _serverFilesLoading = true;
        _serverFilesError = '';
      });
    }
    try {
      final List<ServerFile> files = await ApiClient.fetchServerFiles();
      if (mounted) setState(() => _serverFiles = files);
    } catch (e) {
      if (mounted) {
        setState(() {
          _serverFilesError = e is ApiException ? e.message : '读取服务器文件失败：$e';
        });
      }
    } finally {
      if (mounted) setState(() => _serverFilesLoading = false);
    }
  }

  bool _isTextLike(String name) {
    final String lower = name.toLowerCase();
    return lower.endsWith('.txt') ||
        lower.endsWith('.md') ||
        lower.endsWith('.json') ||
        lower.endsWith('.csv') ||
        lower.endsWith('.log') ||
        lower.endsWith('.html') ||
        lower.endsWith('.xml') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.yml');
  }

  Future<void> _shareLocalFile(StoredFile stored) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(stored.file.path)],
          subject: stored.name,
          title: stored.name,
        ),
      );
    } catch (e) {
      _showSnack('分享失败：$e');
    }
  }

  Future<void> _openLocalFile(StoredFile stored) async {
    if (_isTextLike(stored.name)) {
      await _showFileViewer(stored);
    } else {
      await _shareLocalFile(stored);
    }
  }

  Future<void> _downloadServerFile(ServerFile serverFile) async {
    if (serverFile.isDirectory) {
      _showSnack('文件夹不能直接下载。');
      return;
    }
    if (_downloadingServerFiles.contains(serverFile.name)) return;
    setState(() => _downloadingServerFiles.add(serverFile.name));
    try {
      final List<int> bytes = await ApiClient.downloadServerFile(serverFile);
      final File saved = await FileLibrary.importBytes(serverFile.name, bytes);
      await _refreshFiles();
      if (!mounted) return;
      final StoredFile stored = _files.firstWhere(
        (StoredFile f) => f.file.path == saved.path,
        orElse: () => StoredFile(
          file: saved,
          size: bytes.length,
          modified: DateTime.now(),
        ),
      );
      _showSnack('已下载到本地文件库：${stored.name}');
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('下载完成'),
          content: Text('「${stored.name}」已存到本地文件库。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                unawaited(_shareLocalFile(stored));
              },
              child: const Text('分享'),
            ),
            if (stored.name.toLowerCase().endsWith('.apk'))
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  unawaited(_installApk(stored.file));
                },
                child: const Text('安装'),
              )
            else
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  unawaited(_openLocalFile(stored));
                },
                child: const Text('打开'),
              ),
          ],
        ),
      );
    } catch (e) {
      _showSnack(e is ApiException ? e.message : '下载失败：$e');
    } finally {
      if (mounted) {
        setState(() => _downloadingServerFiles.remove(serverFile.name));
      }
    }
  }

  Future<void> _downloadInlineFile(String name) async {
    await _downloadServerFile(
      ServerFile(
        name: name,
        url: ApiClient.serverFileUri(name),
        size: 0,
        modified: null,
        isDirectory: false,
      ),
    );
  }

  Future<void> _installApk(File file) async {
    try {
      const MethodChannel channel = MethodChannel('hermes/files');
      final bool? ok = await channel.invokeMethod<bool>(
        'installApk',
        <String, String>{'path': file.path},
      );
      if (ok != true) _showSnack('拉不起安装界面，可在文件库里分享后安装。');
    } catch (e) {
      _showSnack('拉不起安装界面：$e');
    }
  }

  Future<void> _sendFileToChat(StoredFile stored) async {
    if (_busy) {
      _showSnack('正在等回复，稍后再发。');
      return;
    }
    try {
      String content = await FileLibrary.readText(stored.file);
      final List<int> runes = content.runes.toList();
      bool truncated = false;
      if (runes.length > kSendFileLimit) {
        content = String.fromCharCodes(runes.take(kSendFileLimit));
        truncated = true;
      }
      String text = '【文件：${stored.name}】\n$content';
      if (truncated) {
        text += '\n\n（文件过长，只发送了前 $kSendFileLimit 字）';
      }
      await _sendUserText(text);
    } catch (e) {
      _showSnack('读不到这个文件：$e');
    }
  }

  Future<void> _importFile() async {
    try {
      final PlatformFile? picked = await FilePicker.pickFile();
      if (picked == null) return;
      final List<int> bytes = await picked.readAsBytes();
      final File saved = await FileLibrary.importBytes(picked.name, bytes);
      await _refreshFiles();
      _showSnack('已导入 ${saved.uri.pathSegments.last}');
    } catch (e) {
      _showSnack('导入失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final bool webFull = _tab == 2 && _portalWeb;
    // 左边缘右滑/系统返回手势：打开左侧菜单，不直接退回桌面（真机反馈）。
    // 网页全屏时不拦，仍走网页后退；菜单已开时返回只关菜单。
    return PopScope(
      canPop: webFull,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop &&
            !webFull &&
            !_drawerOpen &&
            DateTime.now().difference(_drawerClosedAt) >
                const Duration(milliseconds: 600)) {
          _scaffoldKey.currentState?.openDrawer();
        }
      },
      child: Scaffold(
      key: _scaffoldKey,
      drawer: _buildConversationDrawer(),
      drawerEdgeDragWidth: 56,
      onDrawerChanged: (bool open) {
        _drawerOpen = open;
        if (!open) _drawerClosedAt = DateTime.now();
      },
      body: SafeArea(
        // 网页全屏也保留状态栏安全区，网页不钻到状态栏下面重叠。
        top: true,
        bottom: !webFull,
        child: Column(
          children: <Widget>[
            if (!webFull) _buildHeader(),
            Expanded(
              child: Stack(
                children: <Widget>[
                  _tabPage(0, _buildChatPage()),
                  _tabPage(1, _buildFilesPage()),
                  _tabPage(
                    2,
                    PortalPage(
                      active: _tab == 2,
                      dark: widget.dark,
                      onWebModeChanged: (bool web) {
                        if (mounted && _portalWeb != web) {
                          setState(() => _portalWeb = web);
                        }
                      },
                      onDownloadSaved: () => unawaited(_refreshFiles()),
                      onSelectMainTab: (int tab) => _selectTab(tab),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _selectTab(int tab) {
    setState(() => _tab = tab);
    if (tab == 1) {
      unawaited(_refreshFiles());
      unawaited(_refreshServerFiles());
    }
  }

  /// Smooth Apple-style tab transition; keeps every page alive.
  Widget _tabPage(int index, Widget child) {
    final bool active = _tab == index;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !active,
        child: AnimatedOpacity(
          opacity: active ? 1 : 0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: AnimatedSlide(
            offset: active ? Offset.zero : const Offset(0.03, 0),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            child: child,
          ),
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext ctx) => SettingsPage(
          dark: widget.dark,
          onToggleDark: widget.onToggleDark,
          onOpenConfigBackup: () => Navigator.of(ctx).push(
            MaterialPageRoute<void>(
              builder: (_) => ConfigBackupPage(
                serverRoot: Uri.parse(gFilesUrl)
                    .replace(path: '', query: null)
                    .toString(),
                authHeader: ApiClient.serverFilesAuth,
              ),
            ),
          ),
        ),
      ),
    );
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _settings = await AppSettings.load();
    unawaited(_refreshBalance());
    if (mounted) {
      setState(() {
        _autoSpeak = prefs.getBool('auto_speak') ?? _autoSpeak;
        _balanceThreshold = prefs.getDouble('balance_threshold') ?? 5;
      });
    }
  }

  void _openBackup() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConfigBackupPage(
          serverRoot:
              Uri.parse(gFilesUrl).replace(path: '', query: null).toString(),
          authHeader: ApiClient.serverFilesAuth,
        ),
      ),
    );
  }


  Widget _buildConversationDrawer() {
    Widget section(String label) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 6),
          child: Text(label,
              style: TextStyle(color: kDim, fontSize: 13, letterSpacing: 0.4)),
        );
    Widget item(IconData icon, String label,
        {bool selected = false, required VoidCallback onTap}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: ListTile(
          dense: false,
          visualDensity: const VisualDensity(vertical: -1),
          leading: Icon(icon, size: 23, color: kText),
          title: Text(label,
              style: TextStyle(
                  color: kText,
                  fontSize: 17,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
          selected: selected,
          selectedTileColor: kCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onTap: onTap,
        ),
      );
    }

    return Drawer(
      width: 330,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 18, 24, 2),
              child: Text('神',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5)),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: <Widget>[
                  section('版块'),
                  item(Icons.chat_bubble_outline, '对话',
                      selected: _tab == 0, onTap: () {
                    Navigator.of(context).pop();
                    _selectTab(0);
                  }),
                  item(Icons.folder_outlined, '文件库',
                      selected: _tab == 1, onTap: () {
                    Navigator.of(context).pop();
                    _selectTab(1);
                  }),
                  item(Icons.explore_outlined, '探索',
                      selected: _tab == 2, onTap: () {
                    Navigator.of(context).pop();
                    _selectTab(2);
                  }),
                  item(Icons.dns_outlined, '服务器', onTap: () {
                    Navigator.of(context).pop();
                    unawaited(_openStatus());
                  }),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                    child: Divider(height: 1, color: kLine),
                  ),
                  section('更多'),
                  item(Icons.settings_outlined, '设置', onTap: () {
                    Navigator.of(context).pop();
                    unawaited(_openSettings());
                  }),
                  item(Icons.schedule_outlined, '定时任务', onTap: () {
                    Navigator.of(context).pop();
                    _openTasks();
                  }),
                  item(Icons.cloud_outlined, '配置备份', onTap: () {
                    Navigator.of(context).pop();
                    _openBackup();
                  }),
                  item(Icons.ios_share_outlined, '导出对话', onTap: () {
                    Navigator.of(context).pop();
                    unawaited(_exportCurrent());
                  }),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                    child: Divider(height: 1, color: kLine),
                  ),
                  section('旁聊'),
                  for (final Conversation conversation
                      in _sortedConversations)
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
                      child: ListTile(
                        selected: conversation.id == _currentConversationId,
                        selectedTileColor: kCard,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        title: Text(
                          conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: kText,
                            fontSize: 16,
                            fontWeight:
                                conversation.id == _currentConversationId
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                          ),
                        ),
                        subtitle: Text(
                          _requests.containsKey(conversation.id)
                              ? '正在思考…'
                              : conversation.preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: kDim, fontSize: 13),
                        ),
                        trailing: Text(
                          _formatConversationTime(conversation.updatedAt),
                          style: TextStyle(color: kDim, fontSize: 12),
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          _selectTab(0);
                          _switchConversation(conversation);
                        },
                        onLongPress: () =>
                            _showConversationMenu(conversation),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                children: <Widget>[
                  glass(
                    radius: 24,
                    child: IconButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        unawaited(_openSettings());
                      },
                      icon: const Icon(Icons.settings_outlined),
                      tooltip: '设置',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: glass(
                      radius: 24,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () {
                          Navigator.of(context).pop();
                          _openSearch();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.search, size: 20, color: kDim),
                              const SizedBox(width: 8),
                              Text('搜索',
                                  style: TextStyle(color: kDim, fontSize: 15)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  glass(
                    radius: 24,
                    child: IconButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        _selectTab(0);
                        _newConversation();
                      },
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: '新建旁聊',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final String title = _tab == 0
        ? _conversation.title
        : _tab == 1
            ? '文件库'
            : '探索';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      child: glass(
        radius: 24,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: <Widget>[
              IconButton(
                onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                icon: const Icon(Icons.menu),
                tooltip: '导航',
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: kText,
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3),
                ),
              ),
              if (_tab == 0)
                IconButton(
                  onPressed: () async {
                    final bool turningOff = _autoSpeak;
                    setState(() => _autoSpeak = !_autoSpeak);
                    if (turningOff) await _stopTts();
                    final SharedPreferences prefs =
                        await SharedPreferences.getInstance();
                    await prefs.setBool('auto_speak', _autoSpeak);
                    _showSnack(_autoSpeak ? '回复自动朗读已开' : '回复自动朗读已关');
                  },
                  icon: Icon(_autoSpeak
                      ? Icons.volume_up_outlined
                      : Icons.volume_off_outlined),
                  tooltip: '回复自动朗读',
                ),
              IconButton(
                onPressed: () => unawaited(widget.onToggleDark()),
                icon: Icon(widget.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined),
                tooltip: widget.dark ? '切浅色' : '切深色',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChatPage() {
    return Column(
      children: <Widget>[
        Expanded(
          child: Stack(
            children: <Widget>[
              SelectionArea(
                child: ListView.builder(
                  controller: _chatScrollController,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            itemCount: _displayMessages.length,
            itemBuilder: (BuildContext context, int index) {
              return _MessageView(
                key: ValueKey<String>(_displayMessages[index].id),
                message: _displayMessages[index],
                onCopy: _copyText,
                onSave: _saveReply,
                onSpeak: (String t) => _speak(t, toggle: true),
                onRetry: _retryLast,
                retryEnabled: !_busy,
                onDownloadFile: _downloadInlineFile,
                  );
                },
                ),
              ),
              if (_showJumpToBottom)
                Positioned(
                  right: 14,
                  bottom: 10,
                  child: Material(
                    color: kCard,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: IconButton(
                      onPressed: _jumpToBottom,
                      icon: Icon(Icons.keyboard_arrow_down, color: kText),
                      tooltip: '直达底部',
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_speechStatus.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Text(
              _speechStatus,
              textAlign: TextAlign.center,
              style: const TextStyle(color: kAccent, fontSize: 14),
            ),
          ),
        if (_waitStatus.isNotEmpty || _status.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: kReasonBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: kLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                InkWell(
                  onTap: () => setState(
                      () => _liveActivityExpanded = !_liveActivityExpanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          _liveActivityExpanded
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_right,
                          size: 16,
                          color: kDim,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            _waitStatus.isNotEmpty ? _waitStatus : _status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: kDim, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_liveActivityExpanded &&
                    _currentRequest != null &&
                    _currentRequest!.activity.isNotEmpty) ...<Widget>[
                  for (final String line
                      in _currentRequest!.activity.length > 6
                          ? _currentRequest!.activity.sublist(
                              _currentRequest!.activity.length - 6)
                          : _currentRequest!.activity)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(color: kDim, fontSize: 12.5, height: 1.35),
                      ),
                    ),
                  const SizedBox(height: 6),
                ],
              ],
            ),
          ),
        if (_pendingImages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text('待发送图片 ${_pendingImages.length} 张，可继续添加或打字，点发送一起发',
                    style: TextStyle(color: kDim, fontSize: 12.5)),
                const SizedBox(height: 6),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pendingImages.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (BuildContext c, int i) => Stack(
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(_pendingImages[i].file,
                              width: 72, height: 72, fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: GestureDetector(
                            onTap: () => setState(
                                () => _pendingImages.removeAt(i)),
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                color: Color(0xAA000000),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close,
                                  size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              IconButton.outlined(
                onPressed: _showAttachMenu,
                icon: const Icon(Icons.add),
                tooltip: '发图片 / 上传文件',
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => unawaited(
                    _listening ? _stopSpeech() : _startSpeech()),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _listening ? kErrorText : kCard,
                    ),
                  child: Icon(
                    _listening ? Icons.mic : Icons.mic_none_outlined,
                    color: _listening ? Colors.white : kText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _inputController,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: '输入消息…',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: kLine),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: kLine),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: kAccent),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _ContextRing(
                ratio: _contextRatio,
                used: _effectiveUsedTokens,
                limit: _contextLimit,
                onTap: () => _showTokenDetail(),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                height: 48,
                child: FilledButton(
                  onPressed: _busy ? _cancelActiveRequest : _sendFromInput,
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    backgroundColor: _busy ? kErrorText : kAccent,
                  ),
                  child: Icon(
                    _busy ? Icons.stop : Icons.arrow_upward,
                    size: 24,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SearchPage(
          conversations: _sortedConversations,
          onPick: (Conversation c) {
            Navigator.of(context).pop();
            _switchConversation(c);
          },
        ),
      ),
    );
  }

  Future<void> _exportCurrent() async {
    final Conversation conversation = _conversation;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('导出对话'),
        content: Text(
            '把「${conversation.title}」导出为 Markdown 存入文件库吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('导出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final StringBuffer out = StringBuffer('# ${conversation.title}\n\n');
    for (final ChatMessage m in conversation.displayMessages) {
      out.writeln(m.role == 'user' ? '## 我' : '## Hermes');
      out.writeln();
      out.writeln(m.content);
      out.writeln();
    }
    try {
      final File file = await FileLibrary.saveText(
        '对话导出-${conversation.title}.md',
        out.toString(),
      );
      await _refreshFiles();
      if (!mounted) return;
      setState(() => _tab = 1);
      _showSnack('已导出到文件库：${file.uri.pathSegments.last}');
    } catch (e) {
      _showSnack('导出失败：$e');
    }
  }

  Future<void> _openStatus() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
          builder: (_) =>
              _ServerStatusPage(activeBaseUrl: _settings.baseUrl)),
    );
    _settings = await AppSettings.load();
    if (mounted) setState(() {});
  }

  Future<void> _showAttachMenu() async {
    final String? action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('选图片（可多选，进待传区）'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照添加（进待传区）'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('上传文件到服务器'),
              onTap: () => Navigator.of(context).pop('upload'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'upload') {
      await _uploadToServer();
    } else if (action == 'gallery') {
      await _pickImagesToPending();
    } else if (action == 'camera') {
      await _takePhotoToPending();
    }
  }

  void _addPendingImage(File file, List<int> bytes) {
    if (bytes.length > 8 * 1024 * 1024) {
      _showSnack('有图片超过 8MB，已跳过。');
      return;
    }
    setState(() {
      _tab = 0;
      _pendingImages.add(_PendingImage(file, bytes));
    });
  }

  Future<void> _pickImagesToPending() async {
    try {
      final List<PlatformFile> picked =
          await FilePicker.pickFiles(type: FileType.image);
      for (final PlatformFile p in picked) {
        final List<int> bytes = await p.readAsBytes();
        final File saved = await FileLibrary.importBytes(p.name, bytes);
        _addPendingImage(saved, bytes);
      }
      if (picked.isNotEmpty) {
        _showSnack('已加入待传区 ${_pendingImages.length} 张，点发送才发');
      }
    } catch (e) {
      _showSnack('选图失败：$e');
    }
  }

  Future<void> _takePhotoToPending() async {
    try {
      const MethodChannel channel = MethodChannel('hermes/files');
      final String? path = await channel.invokeMethod<String>('takePhoto');
      if (path == null) return;
      final List<int> bytes = await File(path).readAsBytes();
      final File saved = await FileLibrary.importBytes(
        '拍照-${DateTime.now().millisecondsSinceEpoch}.jpg',
        bytes,
      );
      _addPendingImage(saved, bytes);
      _showSnack('已加入待传区 ${_pendingImages.length} 张，点发送才发');
    } catch (e) {
      _showSnack('拍照失败：$e');
    }
  }

  Future<void> _sendPendingImages(String rawText) async {
    if (_busy || _pendingImages.isEmpty) return;
    final List<_PendingImage> images =
        List<_PendingImage>.from(_pendingImages);
    final String text =
        rawText.isEmpty ? '看看这些图，描述一下内容。' : rawText;
    _inputController.clear();
    final Conversation conversation = _conversation;
    setState(() {
      _tab = 0;
      _pendingImages.clear();
      conversation.displayMessages.add(
        ChatMessage(
          role: 'user',
          content: text,
          imagePath: images.first.file.path,
          imagePaths: images.map((_PendingImage p) => p.file.path).toList(),
        ),
      );
      conversation.apiMessages.add(<String, String>{
        'role': 'user',
        'content': '【图片×${images.length}】$text',
      });
      conversation.touch();
    });
    await _persistConversations(force: true);
    _scrollChatToBottom(force: true);
    final List<Map<String, dynamic>> messages = conversation.apiMessages
        .take(conversation.apiMessages.length - 1)
        .map((Map<String, String> m) => Map<String, dynamic>.from(m))
        .toList();
    final List<Map<String, dynamic>> parts = <Map<String, dynamic>>[
      <String, dynamic>{'type': 'text', 'text': text},
    ];
    for (final _PendingImage p in images) {
      final String lower = p.file.path.toLowerCase();
      final String mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.gif')
          ? 'image/gif'
          : lower.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg';
      parts.add(<String, dynamic>{
        'type': 'image_url',
        'image_url': <String, String>{
          'url': 'data:$mime;base64,${base64Encode(p.bytes)}',
        },
      });
    }
    messages.add(<String, dynamic>{'role': 'user', 'content': parts});
    await _requestReply(conversation, text, overrideMessages: messages);
  }

  Future<void> _editQuickCommand(int? index) async {
    final TextEditingController controller = TextEditingController(
      text: index == null ? '' : _quickCommands[index],
    );
    final String? action = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(index == null ? '添加快捷指令' : '编辑快捷指令'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '点一下就发送的指令文本'),
        ),
        actions: <Widget>[
          if (index != null)
            TextButton(
              onPressed: () => Navigator.of(context).pop('delete'),
              child: const Text('删除', style: TextStyle(color: kErrorText)),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('save'),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    final String value = controller.text.trim();
    controller.dispose();
    if (!mounted || action == null) return;
    setState(() {
      if (action == 'delete' && index != null) {
        _quickCommands.removeAt(index);
      } else if (action == 'save' && value.isNotEmpty) {
        if (index == null) {
          _quickCommands.add(value);
        } else {
          _quickCommands[index] = value;
        }
      }
    });
    await _saveQuickCommands();
  }

  void _openTasks() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const _TasksPage()),
    );
  }

  Future<void> _uploadToServer() async {
    try {
      final PlatformFile? picked = await FilePicker.pickFile();
      if (picked == null) return;
      final List<int> bytes = await picked.readAsBytes();
      if (bytes.length > 50 * 1024 * 1024) {
        _showSnack('文件超过 50MB，传不了。');
        return;
      }
      setState(() => _status = '正在上传 ${picked.name}…');
      await ApiClient.uploadServerFile(picked.name, bytes);
      if (!mounted) return;
      setState(() => _status = '已上传到服务器：${picked.name}');
      _showSnack('已上传到服务器：${picked.name}');
      unawaited(_refreshServerFiles());
    } catch (e) {
      if (mounted) setState(() => _status = '');
      _showSnack(e is ApiException ? e.message : '上传失败：$e');
    }
  }

  Future<void> _deleteServerFile(ServerFile serverFile) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('删除服务器文件'),
        content: Text('确定删除服务器上的「${serverFile.name}」吗？服务器出件箱里的真文件会一并删除。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: kErrorText),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiClient.deleteServerFile(serverFile.name);
      _showSnack('已删除服务器文件：${serverFile.name}');
      await _refreshServerFiles();
    } catch (e) {
      _showSnack(e is ApiException ? e.message : '删除失败：$e');
    }
  }

  void _showTokenDetail() {
    // 先弹窗、余额后台刷新：以前等网络查完余额才弹窗，
    // 网络不稳时点下去卡一下才出来（真机反馈）。
    final Conversation conversation = _conversation;
    List<String> buildLines() {
      final Map<String, dynamic>? last = conversation.lastUsage;
      final List<String> lines = <String>[
        '上下文：约 $_effectiveUsedTokens / $_contextLimit token（${(_contextRatio * 100).toStringAsFixed(1)}%）',
        if (_balanceValue != null)
          'DeepSeek 余额：¥${_balanceValue!.toStringAsFixed(2)}'
        else if (_balanceKey.isEmpty)
          '余额：未配置 DeepSeek Key，查不到'
        else
          '余额：查询中…',
      ];
      if (last != null) {
        final int prompt = (last['prompt_tokens'] as num?)?.toInt() ?? 0;
        final int completion = (last['completion_tokens'] as num?)?.toInt() ?? 0;
        lines.add('本次：输入 $prompt / 输出 $completion / 合计 ${prompt + completion}');
        final int cached = cachedTokensOf(last);
        if (cached >= 0) {
          lines.add(
            '缓存命中：$cached token（命中率 ${prompt > 0 ? (cached * 100.0 / prompt).toStringAsFixed(1) : '0.0'}%）',
          );
          final int? miss = (last['prompt_cache_miss_tokens'] as num?)?.toInt();
          if (miss != null) lines.add('缓存未命中：$miss token');
        } else {
          lines.add('缓存命中：Hermes 网关未返回缓存数据');
        }
      }
      if (conversation.usageRequests > 0) {
        lines.add(
          '本对话累计：${conversation.usageRequests} 次请求，输入 ${conversation.usagePrompt} / 输出 ${conversation.usageCompletion} / 总消耗 ${conversation.usagePrompt + conversation.usageCompletion}',
        );
        if (conversation.usageCachedKnown) {
          lines.add(
            '缓存命中累计：${conversation.usageCached} token（命中率 ${conversation.usagePrompt > 0 ? (conversation.usageCached * 100.0 / conversation.usagePrompt).toStringAsFixed(1) : '0.0'}%）',
          );
        }
      }
      return lines;
    }

    StateSetter? refreshDialog;
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setDialogState) {
          refreshDialog = setDialogState;
          return AlertDialog(
            title: const Text('Token 详情'),
            content: SelectableText(buildLines().join('\n'),
                style: const TextStyle(height: 1.6)),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() => refreshDialog = null);
    unawaited(_refreshBalance().then((_) {
      // 余额回来只刷新弹窗内容，不阻塞打开。
      refreshDialog?.call(() {});
    }));
  }

  Widget _buildFilesPage() {
    final String q = _fileQuery.trim().toLowerCase();
    final List<ServerFile> serverShown = q.isEmpty
        ? _serverFiles
        : _serverFiles
            .where((ServerFile f) => f.name.toLowerCase().contains(q))
            .toList();
    final List<StoredFile> localShown = q.isEmpty
        ? _files
        : _files
            .where((StoredFile f) => f.name.toLowerCase().contains(q))
            .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: <Widget>[
        Text('文件库',
            style: TextStyle(
                fontSize: 26, fontWeight: FontWeight.w800, color: kText)),
        const SizedBox(height: 4),
        Text('服务器成品 ${_serverFiles.length} 个 · 本地 ${_files.length} 个',
            style: TextStyle(color: kDim, fontSize: 13.5)),
        const SizedBox(height: 14),
        TextField(
          onChanged: (String v) => setState(() => _fileQuery = v),
          decoration: InputDecoration(
            hintText: '搜索文件',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: kCard,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kLine),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: kLine),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _showNewFileDialog,
                icon: const Icon(Icons.note_add_outlined),
                label: const Text('新建文件'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _importFile,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('导入文件'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              onPressed: () {
                unawaited(_refreshFiles());
                unawaited(_refreshServerFiles());
              },
              icon: const Icon(Icons.refresh),
              tooltip: '刷新',
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                '服务器文件',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            if (_serverFilesLoading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              TextButton.icon(
                onPressed: _refreshServerFiles,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('刷新'),
              ),
          ],
        ),
        Text(
          'Hermes 做好的成品会放在这里，点下载存到本地文件库。',
          style: TextStyle(color: kDim, fontSize: 13),
        ),
        const SizedBox(height: 10),
        if (_serverFilesError.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kErrorBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _serverFilesError,
              style: TextStyle(color: kErrorText, height: 1.45),
            ),
          )
        else if (!_serverFilesLoading && serverShown.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('服务器上暂时没有文件。', style: TextStyle(color: kDim)),
          )
        else
          ...serverShown.map(_buildServerFileCard),
        const SizedBox(height: 20),
        const Text(
          '本地文件库',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (localShown.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              '文件库是空的。\n长按一条回复可存入文件库，或点上方「新建文件 / 导入文件」。',
              style: TextStyle(color: kDim, fontSize: 15, height: 1.5),
            ),
          )
        else
          ...localShown.map(_buildLocalFileCard),
        const SizedBox(height: 8),
        Text(
          '本地共 ${_files.length} 个文件，存在应用内部目录。导入走系统文件选择器。',
          style: TextStyle(color: kDim, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildServerFileCard(ServerFile serverFile) {
    final bool downloading = _downloadingServerFiles.contains(serverFile.name);
    final String meta = <String>[
      if (serverFile.isDirectory) '文件夹' else _formatSize(serverFile.size),
      if (serverFile.modified != null) _formatDate(serverFile.modified!),
    ].join(' · ');
    return Card(
      elevation: 0,
      color: kCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Row(
          children: <Widget>[
            Icon(
              serverFile.isDirectory
                  ? Icons.folder_outlined
                  : Icons.insert_drive_file_outlined,
              color: kDim,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    serverFile.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (meta.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      style: TextStyle(color: kDim, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (!serverFile.isDirectory)
              IconButton.outlined(
                onPressed: () => _deleteServerFile(serverFile),
                icon: Icon(Icons.delete_outline, color: kErrorText),
                tooltip: '删除服务器文件',
              ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: downloading || serverFile.isDirectory
                  ? null
                  : () => _downloadServerFile(serverFile),
              icon: downloading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.download_outlined, size: 18),
              label: Text(downloading ? '下载中' : '下载'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocalFileCard(StoredFile stored) {
    return Card(
      elevation: 0,
      color: kCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              stored.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              '${_formatSize(stored.size)} · ${_formatDate(stored.modified)}',
              style: TextStyle(color: kDim, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton(
                  onPressed: () => _openLocalFile(stored),
                  child: const Text('打开'),
                ),
                OutlinedButton(
                  onPressed: () => _shareLocalFile(stored),
                  child: const Text('分享'),
                ),
                FilledButton(
                  onPressed: () => _sendFileToChat(stored),
                  child: const Text('发送到对话'),
                ),
                OutlinedButton(
                  onPressed: () => _deleteFile(stored),
                  style: OutlinedButton.styleFrom(foregroundColor: kErrorText),
                  child: const Text('删除'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  }

  String _formatDate(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
  }

  Future<void> _deleteFile(StoredFile stored) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('删除文件'),
        content: Text('确定删除「${stored.name}」吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: kErrorText),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await stored.file.delete();
      await _refreshFiles();
      _showSnack('已删除 ${stored.name}');
    } catch (e) {
      _showSnack('删除失败：$e');
    }
  }

  Future<void> _showFileViewer(StoredFile stored) async {
    String content;
    try {
      content = await FileLibrary.readText(stored.file);
    } catch (e) {
      _showSnack('读不到这个文件：$e');
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(stored.name),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              content.isEmpty ? '（空文件）' : content,
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => _shareLocalFile(stored),
            child: const Text('分享'),
          ),
          TextButton(
            onPressed: () => _copyText(content, message: '已复制文件内容'),
            child: const Text('复制'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              unawaited(_sendFileToChat(stored));
            },
            child: const Text('发送到对话'),
          ),
        ],
      ),
    );
  }

  Future<void> _showNewFileDialog() async {
    final TextEditingController nameController = TextEditingController();
    final TextEditingController bodyController = TextEditingController();
    final bool? save = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('新建文件'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('文件名（不写扩展名自动加 .txt）'),
                const SizedBox(height: 8),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(hintText: '例如 笔记'),
                ),
                const SizedBox(height: 16),
                const Text('内容（可粘贴文本）'),
                const SizedBox(height: 8),
                TextField(
                  controller: bodyController,
                  minLines: 8,
                  maxLines: 14,
                  decoration: const InputDecoration(
                    hintText: '在这里输入或粘贴内容…',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('保存到文件库'),
          ),
        ],
      ),
    );
    if (save == true) {
      final String name = FileLibrary.sanitizeName(
        nameController.text,
        addTxtIfNoExtension: true,
      );
      try {
        await FileLibrary.saveText(name, bodyController.text);
        await _refreshFiles();
        _showSnack('已保存 $name');
      } catch (e) {
        _showSnack('保存失败：$e');
      }
    }
    nameController.dispose();
    bodyController.dispose();
  }
}

class _ContextRing extends StatelessWidget {
  const _ContextRing({
    required this.ratio,
    required this.used,
    required this.limit,
    required this.onTap,
  });

  final double ratio;
  final int used;
  final int limit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool danger = ratio > 0.85;
    final Color color = danger ? const Color(0xFFD92D20) : kAccent;
    return Tooltip(
      message: '上下文约 $used / $limit token',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              SizedBox(
                width: 42,
                height: 42,
                child: CircularProgressIndicator(
                  value: math.max(ratio, 0.001),
                  strokeWidth: 4,
                  backgroundColor: kLine,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              Text(
                '${(ratio * 100).round()}%',
                style: TextStyle(
                  color: danger ? color : kDim,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageView extends StatefulWidget {
  const _MessageView({
    super.key,
    required this.message,
    required this.onCopy,
    required this.onSave,
    required this.onSpeak,
    required this.onRetry,
    required this.retryEnabled,
    required this.onDownloadFile,
  });

  final ChatMessage message;
  final Future<void> Function(String text, {String message}) onCopy;
  final Future<void> Function(String text) onSave;
  final Future<void> Function(String text) onSpeak;
  final Future<void> Function() onRetry;
  final bool retryEnabled;
  final Future<void> Function(String name) onDownloadFile;

  @override
  State<_MessageView> createState() => _MessageViewState();
}

class _MessageViewState extends State<_MessageView> {
  bool _reasoningExpanded = false;
  int _shown = 1 << 30;
  bool _animating = false;
  Timer? _typeTimer;

  @override
  void initState() {
    super.initState();
    if (widget.message.isStreaming) {
      _animating = true;
      _shown = 0;
      _startTypewriter();
    }
  }

  void _startTypewriter() {
    _typeTimer?.cancel();
    _typeTimer = Timer.periodic(const Duration(milliseconds: 28), (_) {
      if (!mounted) return;
      // 省电：App 在后台时打字机暂停，回前台继续。
      if (WidgetsBinding.instance.lifecycleState !=
          AppLifecycleState.resumed) {
        return;
      }
      final int total = widget.message.content.length;
      if (_shown >= total) {
        if (!widget.message.isStreaming) {
          _typeTimer?.cancel();
          _animating = false;
        }
        return;
      }
      final int step = ((total - _shown) / 40).ceil().clamp(1, 12);
      setState(() => _shown = math.min(total, _shown + step));
    });
  }

  @override
  void dispose() {
    _typeTimer?.cancel();
    super.dispose();
  }
  bool _activityExpanded = false;
  bool _reasoningTouched = false;

  @override
  void didUpdateWidget(covariant _MessageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 思考过程默认折叠，只有用户主动点开才展开（流式也不自动展开）。
    if (widget.message.isStreaming && !_animating) {
      _animating = true;
      _shown = 0;
      _startTypewriter();
    }
  }

  Future<void> _showLongPressMenu() async {
    final String? action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('复制全文'),
              onTap: () => Navigator.of(context).pop('copy'),
            ),
            ListTile(
              leading: const Icon(Icons.volume_up_outlined),
              title: const Text('朗读'),
              onTap: () => Navigator.of(context).pop('speak'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: const Text('存入文件库'),
              onTap: () => Navigator.of(context).pop('save'),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('取消'),
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
    if (action == 'copy') {
      await widget.onCopy(widget.message.content, message: '已复制全文');
    } else if (action == 'save') {
      await widget.onSave(widget.message.content);
    } else if (action == 'speak') {
      await widget.onSpeak(widget.message.content);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ChatMessage message = widget.message;
    if (message.role == 'user') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            Flexible(
              child: GestureDetector(
                onLongPress: _showLongPressMenu,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.82,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: kUserBubble,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (message.imagePaths
                          .any((String p) => File(p).existsSync())) ...<Widget>[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final String p in message.imagePaths)
                              if (File(p).existsSync())
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(
                                    File(p),
                                    width: message.imagePaths.length == 1
                                        ? 220
                                        : 104,
                                    height: message.imagePaths.length == 1
                                        ? null
                                        : 104,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        message.content,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.45,
                          color: kText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (message.isError) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            GestureDetector(
              onLongPress: _showLongPressMenu,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kErrorBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  message.content,
                  style: const TextStyle(
                    color: kErrorText,
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
              ),
            ),
            if (message.canRetry) ...<Widget>[
              const SizedBox(height: 8),
              FilledButton(
                onPressed: widget.retryEnabled ? widget.onRetry : null,
                child: const Text('重试上一条'),
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!message.isStreaming && message.activity.isNotEmpty) ...<Widget>[
            OutlinedButton.icon(
              onPressed: () => setState(() => _activityExpanded = !_activityExpanded),
              icon: Icon(
                _activityExpanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                size: 18,
              ),
              label: Text('执行记录（${message.activity.length} 条）'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kDim,
                visualDensity: VisualDensity.compact,
              ),
            ),
            if (_activityExpanded) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 190),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kReasonBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    message.activity.join('\n'),
                    style: TextStyle(color: kDim, fontSize: 13, height: 1.5),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
          ],
          if (message.reasoning.trim().isNotEmpty) ...<Widget>[
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _reasoningTouched = true;
                  _reasoningExpanded = !_reasoningExpanded;
                });
              },
              icon: Icon(
                _reasoningExpanded
                    ? Icons.keyboard_arrow_down
                    : Icons.keyboard_arrow_right,
                size: 18,
              ),
              label: Text(message.isStreaming ? '思考过程（实时）' : '思考过程'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kDim,
                visualDensity: VisualDensity.compact,
              ),
            ),
            if (_reasoningExpanded) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 190),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kReasonBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine),
                ),
                child: SingleChildScrollView(
                  reverse: message.isStreaming,
                  child: Text(
                    message.reasoning,
                    style: TextStyle(
                      color: kDim,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
          ],
          if (message.content.isEmpty && message.isStreaming)
            Text(
              '正在思考…',
              style: TextStyle(fontSize: 16, height: 1.55, color: kDim),
            )
          else
            ..._buildContentSegments(context, message,
                contentOverride: _animating
                    ? message.content.substring(
                        0, math.min(_shown, message.content.length))
                    : null),
        ],
      ),
    );
  }
}

final RegExp kFileMarkerPattern = RegExp(r'\[\[file:([^\]\n]+)\]\]');

List<Widget> _buildContentSegments(
  BuildContext context,
  ChatMessage message, {
  String? contentOverride,
}) {
  String content = contentOverride ?? message.content;
  if (message.isStreaming) {
    final int partial = content.lastIndexOf('[[file:');
    if (partial >= 0 &&
        !kFileMarkerPattern.hasMatch(content.substring(partial))) {
      content = content.substring(0, partial);
    }
  }
  final List<Widget> widgets = <Widget>[];
  int cursor = 0;
  for (final RegExpMatch match in kFileMarkerPattern.allMatches(content)) {
    final String before = content.substring(cursor, match.start).trim();
    if (before.isNotEmpty) {
      widgets.add(_replyBubble(context, before));
      widgets.add(const SizedBox(height: 10));
    }
    final String name = match.group(1)!.trim();
    if (name.isNotEmpty && !name.contains('/') && !name.contains('\\')) {
      widgets.add(_InlineFileCard(name: name));
      widgets.add(const SizedBox(height: 10));
    }
    cursor = match.end;
  }
  final String rest = content.substring(cursor).trim();
  if (rest.isNotEmpty) {
    widgets.add(_replyBubble(context, rest));
    widgets.add(const SizedBox(height: 10));
  }
  if (widgets.isNotEmpty && widgets.last is SizedBox) {
    widgets.removeLast();
  }
  return widgets;
}

/// 一条回复完整一个框，不再按段落截断分开。
Widget _replyBubble(BuildContext context, String text) {
  return Align(
    alignment: Alignment.centerLeft,
    child: Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.92,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(6),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(color: kLine),
      ),
      // Plain Text, not SelectableText: SelectableText creates its own
      // scrollable and traps vertical drags inside the bubble. The chat
      // list's SelectionArea still provides long-press selection/copy.
      child: Text(
        text,
        style: TextStyle(fontSize: 16, height: 1.55, color: kText),
      ),
    ),
  );
}

class _InlineFileCard extends StatelessWidget {
  const _InlineFileCard({required this.name});

  final String name;

  bool get _isImage {
    final String lower = name.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.webp');
  }

  bool get _isApk => name.toLowerCase().endsWith('.apk');

  @override
  Widget build(BuildContext context) {
    final _MessageViewState? parent = context
        .findAncestorStateOfType<_MessageViewState>();
    final Uri url = ApiClient.serverFileUri(name);
    final Map<String, String> headers = <String, String>{
      HttpHeaders.authorizationHeader: ApiClient.serverFilesAuth,
    };
    if (_isImage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          GestureDetector(
            onTap: () => _showFullImage(context, url, headers),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                url.toString(),
                headers: headers,
                fit: BoxFit.cover,
                loadingBuilder:
                    (
                      BuildContext context,
                      Widget child,
                      ImageChunkEvent? progress,
                    ) {
                      if (progress == null) return child;
                      return Container(
                        width: 220,
                        height: 160,
                        color: kReasonBg,
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(),
                      );
                    },
                errorBuilder:
                    (BuildContext context, Object error, StackTrace? stack) {
                      return _fileRow(context, parent, failed: true);
                    },
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(name, style: TextStyle(color: kDim, fontSize: 12)),
        ],
      );
    }
    return _fileRow(context, parent, failed: false);
  }

  Widget _fileRow(
    BuildContext context,
    _MessageViewState? parent, {
    required bool failed,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kLine),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            _isApk
                ? Icons.android_outlined
                : _isImage
                ? Icons.image_outlined
                : Icons.insert_drive_file_outlined,
            color: kAccent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              failed ? '$name（预览加载失败）' : name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: kText),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: parent == null
                ? null
                : () => unawaited(parent.widget.onDownloadFile(name)),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text(_isApk ? '下载安装' : '下载'),
          ),
        ],
      ),
    );
  }

  void _showFullImage(
    BuildContext context,
    Uri url,
    Map<String, String> headers,
  ) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Image.network(url.toString(), headers: headers),
        ),
      ),
    );
  }
}

class _SearchPage extends StatefulWidget {
  const _SearchPage({required this.conversations, required this.onPick});

  final List<Conversation> conversations;
  final void Function(Conversation conversation) onPick;

  @override
  State<_SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<_SearchPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final String q = _query.trim().toLowerCase();
    final List<({Conversation conversation, ChatMessage message})> hits =
        <({Conversation conversation, ChatMessage message})>[];
    if (q.isNotEmpty) {
      for (final Conversation c in widget.conversations) {
        for (final ChatMessage m in c.displayMessages) {
          if (m.content.toLowerCase().contains(q)) {
            hits.add((conversation: c, message: m));
          }
        }
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('搜索消息'),
        backgroundColor: kBg,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: '输入关键词，跨所有对话搜索',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (String v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: q.isEmpty
                  ? Center(
                      child: Text('输入关键词开始搜索', style: TextStyle(color: kDim)),
                    )
                  : hits.isEmpty
                  ? Center(
                      child: Text('没找到相关消息', style: TextStyle(color: kDim)),
                    )
                  : ListView.builder(
                      itemCount: hits.length,
                      itemBuilder: (BuildContext context, int index) {
                        final hit = hits[index];
                        return ListTile(
                          title: Text(
                            hit.conversation.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            hit.message.content.replaceAll(RegExp(r'\s+'), ' '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => widget.onPick(hit.conversation),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerEntry {
  _ServerEntry(this.name, this.host, this.port,
      {this.baseUrl = '', this.filesUser = '', this.filesPass = '',
      this.gatewayKey = '', this.isActive = false});
  String name;
  final String host;
  final int port;
  String baseUrl;
  String filesUser;
  String filesPass;
  String gatewayKey;
  bool isActive;
  int? pingMs;
  bool checking = true;
  String get status =>
      checking ? '检测中' : (pingMs == null ? '离线' : (pingMs! > 800 ? '网络异常' : '在线'));
  bool get hasCreds => filesUser.isNotEmpty && filesPass.isNotEmpty;
  String get root => baseUrl.isNotEmpty ? baseUrl : 'http://$host:$port';
  String get auth => hasCreds
      ? ApiClient.basicAuth(filesUser, filesPass)
      : (isActive ? ApiClient.serverFilesAuth : '');
}

class _ServerStatusPage extends StatefulWidget {
  const _ServerStatusPage({required this.activeBaseUrl});
  final String activeBaseUrl;

  @override
  State<_ServerStatusPage> createState() => _ServerStatusPageState();
}

class _ServerStatusPageState extends State<_ServerStatusPage> {
  List<_ServerEntry> _servers = <_ServerEntry>[];
  bool _restarting = false;
  String _activeBase = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // Same address the chat page actually talks to.
    String activeBase =
        _activeBase.isNotEmpty ? _activeBase : widget.activeBaseUrl;
    if (activeBase.isEmpty) {
      activeBase = prefs.getString('base_url') ?? '';
    }
    if (activeBase.isEmpty) activeBase = kDefaultUrl;
    _activeBase = activeBase;
    Map<String, dynamic> secrets = <String, dynamic>{};
    try {
      final dynamic d = jsonDecode(prefs.getString('server_secrets') ?? '{}');
      if (d is Map) secrets = Map<String, dynamic>.from(d);
    } catch (_) {}
    final List<_ServerEntry> list = <_ServerEntry>[];
    final Set<String> seen = <String>{};
    void addEntry(String name, String base, String host, int port) {
      final String key = base.isNotEmpty ? base : '$host:$port';
      if (key.isEmpty || seen.contains(key)) return;
      seen.add(key);
      final Map sec = secrets[key] is Map ? secrets[key] as Map : <dynamic, dynamic>{};
      final bool active = base.isNotEmpty && base == activeBase;
      list.add(_ServerEntry(
        name.isEmpty ? host : name, host, port,
        baseUrl: base,
        filesUser: (sec['files_user'] ?? (active ? gFilesUser : '')).toString(),
        filesPass: (sec['files_pass'] ?? (active ? gFilesPass : '')).toString(),
        gatewayKey: (sec['gateway_key'] ?? '').toString(),
        isActive: active,
      ));
    }
    // 内置主服务器永远在列表里；当前服务器按其真实名字显示，
    // 不把别的服务器冒充主服务器。
    if (kDefaultUrl.isNotEmpty) {
      final Uri du = Uri.parse(kDefaultUrl);
      addEntry('Hermes 主服务器', kDefaultUrl, du.host,
          du.hasPort ? du.port : (du.scheme == 'https' ? 443 : 80));
    }
    final Uri au = Uri.parse(activeBase);
    addEntry('当前服务器', activeBase, au.host,
        au.hasPort ? au.port : (au.scheme == 'https' ? 443 : 80));
    try {
      final List<dynamic> raw =
          jsonDecode(prefs.getString('server_list') ?? '[]') as List<dynamic>;
      for (final dynamic e in raw) {
        if (e is Map) {
          addEntry((e['name'] ?? '').toString(),
              (e['base_url'] ?? '').toString(),
              (e['host'] ?? '').toString(),
              (e['port'] as num?)?.toInt() ?? 80);
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _servers = list);
    unawaited(_pingAll());
  }

  Future<void> _pingAll() async {
    for (final _ServerEntry e in _servers) {
      e.checking = true;
    }
    if (mounted) setState(() {});
    await Future.wait(_servers.map((_ServerEntry e) async {
      e.pingMs = await ApiClient.pingUrl(e.root);
      e.checking = false;
      if (mounted) setState(() {});
    }));
  }

  Future<void> _saveAll() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'server_list',
      jsonEncode(_servers
          .map((_ServerEntry e) => <String, dynamic>{
                'name': e.name,
                'host': e.host,
                'port': e.port,
                'base_url': e.baseUrl,
              })
          .toList()),
    );
    final Map<String, dynamic> secrets = <String, dynamic>{};
    for (final _ServerEntry e in _servers) {
      final String key = e.baseUrl.isNotEmpty ? e.baseUrl : '${e.host}:${e.port}';
      if (e.hasCreds || e.gatewayKey.isNotEmpty) {
        secrets[key] = <String, dynamic>{
          'files_user': e.filesUser,
          'files_pass': e.filesPass,
          'gateway_key': e.gatewayKey,
        };
      }
    }
    await prefs.setString('server_secrets', jsonEncode(secrets));
  }

  Future<void> _addServer() async {
    final TextEditingController nameC = TextEditingController();
    final TextEditingController addrC = TextEditingController();
    final TextEditingController gwC = TextEditingController();
    final TextEditingController userC = TextEditingController();
    final TextEditingController passC = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('添加服务器'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(controller: nameC,
                  decoration: const InputDecoration(labelText: '名称（可选）')),
              TextField(controller: addrC,
                  decoration: const InputDecoration(
                      labelText: '服务器地址', hintText: '如 http://1.2.3.4')),
              TextField(controller: gwC, obscureText: true,
                  decoration: const InputDecoration(labelText: '网关密钥（可选）')),
              TextField(controller: userC,
                  decoration: const InputDecoration(labelText: '文件库账号（可选）')),
              TextField(controller: passC, obscureText: true,
                  decoration: const InputDecoration(labelText: '文件库密码（可选）')),
              const SizedBox(height: 8),
              Text('填了文件库账号密码，才能对这台做模型配置和重启。',
                  style: TextStyle(color: kDim, fontSize: 12.5)),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('添加')),
        ],
      ),
    );
    String addr = addrC.text.trim();
    if (ok != true || addr.isEmpty || !mounted) return;
    if (!addr.startsWith('http://') && !addr.startsWith('https://')) {
      addr = 'http://$addr';
    }
    while (addr.endsWith('/')) {
      addr = addr.substring(0, addr.length - 1);
    }
    final Uri u = Uri.parse(addr);
    if (u.host.isEmpty) return;
    if (_servers.any((_ServerEntry e) => e.baseUrl == addr)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('这台服务器已在列表里')));
      return;
    }
    final _ServerEntry entry = _ServerEntry(
      nameC.text.trim().isEmpty ? u.host : nameC.text.trim(),
      u.host, u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 80),
      baseUrl: addr,
      filesUser: userC.text.trim(),
      filesPass: passC.text.trim(),
      gatewayKey: gwC.text.trim(),
    );
    setState(() => _servers.add(entry));
    await _saveAll();
    entry.pingMs = await ApiClient.pingUrl(entry.root);
    entry.checking = false;
    if (mounted) setState(() {});
  }

  Future<void> _restart(_ServerEntry e) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('重启 ${e.name} 的网关'),
        content: const Text('重启约需几秒，期间对话会短暂断开。确定重启？'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('重启')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _restarting = true);
    try {
      await ApiClient.restartGateway(root: e.root, auth: e.auth);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('已发送重启，几秒后刷新状态')));
      }
      await Future<void>.delayed(const Duration(seconds: 6));
      await _load();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(err is ApiException ? err.message : '重启失败：$err')));
      }
    } finally {
      if (mounted) setState(() => _restarting = false);
    }
  }

  Future<void> _setActive(_ServerEntry e) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('base_url', e.root);
    _activeBase = e.root;
    if (e.gatewayKey.isNotEmpty) {
      await prefs.setString('api_key', e.gatewayKey);
    }
    if (e.hasCreds) {
      await prefs.setString('files_user', e.filesUser);
      await prefs.setString('files_pass', e.filesPass);
      gFilesUser = e.filesUser;
      gFilesPass = e.filesPass;
      gFilesUrl = '${e.root}/files/';
    }
    await prefs.setBool('setup_done', true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已切换当前服务器为 ${e.name}，回对话页生效')));
    }
    await _load();
  }

  Future<void> _detail(_ServerEntry e) async {
    // Open the sheet immediately; IP/geo/status fill in async so
    // tapping a server never feels stuck.
    String ip = e.host;
    String geo = '查询中…';
    Map<String, dynamic>? st;
    bool kicked = false;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setSheet) {
          if (!kicked) {
            kicked = true;
            unawaited(() async {
              final String rip = await ApiClient.resolveIp(e.host);
              if (ctx.mounted) setSheet(() => ip = rip);
              final String g = await ApiClient.ipGeo(rip);
              if (ctx.mounted) setSheet(() => geo = g);
              if (e.auth.isNotEmpty) {
                try {
                  final Map<String, dynamic> s =
                      await ApiClient.fetchServerStatus(
                          root: e.root, auth: e.auth);
                  if (ctx.mounted) setSheet(() => st = s);
                } catch (_) {}
              }
            }());
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('${e.name}${e.isActive ? '（当前）' : ''}',
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  Text('状态：${e.status}${e.pingMs != null ? ' · ${e.pingMs} ms' : ''}'),
                  Text('地址：${e.root}'),
                  Text('IP：$ip'),
                  Text('归属地：$geo'),
                  if (st != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text('网关：${st!['hermes'] ?? '未知'}'),
                    Text('CPU 负载：${st!['load'] ?? '未知'}'),
                    Text('内存：已用 ${st!['mem_used']} / 共 ${st!['mem_total']}'),
                    Text('磁盘：已用 ${st!['disk_used']} / 共 ${st!['disk_total']}（剩 ${st!['disk_free']}）'),
                    Text('运行时间：${st!['uptime'] ?? '未知'}'),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          e.checking = true;
                          setState(() {});
                          e.pingMs = await ApiClient.pingUrl(e.root);
                          e.checking = false;
                          if (mounted) {
                            setState(() {});
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(
                                    content: Text(e.pingMs == null
                                        ? '${e.name} 连接不上'
                                        : '${e.name} 连接 ${e.pingMs} ms')));
                          }
                        },
                        icon: const Icon(Icons.network_ping, size: 18),
                        label: const Text('连接测试'),
                      ),
                      if (e.auth.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(
                              builder: (_) => _ModelConfigPage(
                                  serverName: e.name,
                                  root: e.root,
                                  auth: e.auth),
                            ));
                          },
                          icon:
                              const Icon(Icons.smart_toy_outlined, size: 18),
                          label: const Text('模型配置'),
                        ),
                      if (e.auth.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: _restarting
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  unawaited(_restart(e));
                                },
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: const Text('重启网关'),
                        ),
                      if (!e.isActive)
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            unawaited(_setActive(e));
                          },
                          icon: const Icon(Icons.check_circle_outline,
                              size: 18),
                          label: const Text('设为当前'),
                        ),
                      if (!e.isActive)
                        OutlinedButton.icon(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            setState(() => _servers.remove(e));
                            await _saveAll();
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('删除'),
                        ),
                    ],
                  ),
                  if (e.auth.isEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Text('这台没填文件库账号密码，只能看状态；删掉重加并填上后可做模型配置和重启。',
                        style: TextStyle(color: kDim, fontSize: 12.5)),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Color _dotColor(_ServerEntry e) {
    if (e.checking) return const Color(0xFF8E8E93);
    if (e.pingMs == null) return kErrorText;
    if (e.pingMs! > 800) return const Color(0xFFFF9500);
    return const Color(0xFF34C759);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('服务器状态'),
        backgroundColor: kBg,
        surfaceTintColor: Colors.transparent,
        actions: <Widget>[
          IconButton(
            onPressed: () => unawaited(_load()),
            icon: const Icon(Icons.refresh),
            tooltip: '刷新状态',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addServer,
        icon: const Icon(Icons.add),
        label: const Text('添加服务器'),
      ),
      body: SafeArea(
        child: GridView.count(
          crossAxisCount: 3,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.85,
          children: _servers
              .map((_ServerEntry e) => InkWell(
                    onTap: () => unawaited(_detail(e)),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color: e.isActive ? kAccent : kLine,
                            width: e.isActive ? 1.6 : 1),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Stack(
                            children: <Widget>[
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: kReasonBg,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(Icons.dns_outlined,
                                    size: 28, color: kText),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: _dotColor(e),
                                    shape: BoxShape.circle,
                                    border:
                                        Border.all(color: kCard, width: 2),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                          ),
                          Text(
                            e.checking
                                ? '检测中…'
                                : '${e.status}${e.pingMs != null ? ' ${e.pingMs}ms' : ''}${e.isActive ? ' · 当前' : ''}',
                            style: TextStyle(color: kDim, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }
}

class _TasksPage extends StatefulWidget {
  const _TasksPage();

  @override
  State<_TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<_TasksPage> {
  List<Map<String, dynamic>> _tasks = <Map<String, dynamic>>[];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final List<Map<String, dynamic>> tasks = await ApiClient.fetchTasks();
      if (mounted) {
        setState(() {
          _tasks = tasks;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e is ApiException ? e.message : '拉不到任务：$e';
        });
      }
    }
  }

  String _describe(Map<String, dynamic> task) {
    final Map<String, dynamic> sched = task['schedule'] is Map
        ? Map<String, dynamic>.from(task['schedule'] as Map)
        : <String, dynamic>{};
    if (sched['type'] == 'once') {
      return '一次性 · ${sched['date']} ${sched['time']}';
    }
    return '每天 ${sched['time']}';
  }

  Future<void> _addTask() async {
    final TextEditingController controller = TextEditingController();
    String type = 'daily';
    TimeOfDay time = const TimeOfDay(hour: 9, minute: 0);
    DateTime date = DateTime.now().add(const Duration(days: 1));
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) => AlertDialog(
          title: const Text('新建定时任务'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: '到点让 Hermes 做什么？如：汇报今日新闻',
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(value: 'daily', label: Text('每天')),
                    ButtonSegment<String>(value: 'once', label: Text('一次性')),
                  ],
                  selected: <String>{type},
                  onSelectionChanged: (Set<String> v) =>
                      setLocal(() => type = v.first),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.access_time, size: 18),
                      label: Text(
                        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                      ),
                      onPressed: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: context,
                          initialTime: time,
                        );
                        if (picked != null) setLocal(() => time = picked);
                      },
                    ),
                    if (type == 'once')
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today_outlined, size: 18),
                        label: Text(
                          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                        ),
                        onPressed: () async {
                          final DateTime? picked = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (picked != null) setLocal(() => date = picked);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '任务存在服务器上，到点服务器自动执行，结果推送到手机并出现在对话里。',
                  style: TextStyle(color: kDim, fontSize: 13),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('保存到服务器'),
            ),
          ],
        ),
      ),
    );
    final String content = controller.text.trim();
    controller.dispose();
    if (confirmed != true || content.isEmpty || !mounted) return;
    String two(int v) => v.toString().padLeft(2, '0');
    try {
      await ApiClient.saveTask(<String, dynamic>{
        'content': content,
        'schedule': <String, dynamic>{
          'type': type,
          'time': '${two(time.hour)}:${two(time.minute)}',
          'date': '${date.year}-${two(date.month)}-${two(date.day)}',
        },
        'enabled': true,
      });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已保存到服务器')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.message : '保存失败：$e')),
        );
      }
    }
  }

  Future<void> _toggle(Map<String, dynamic> task, bool enabled) async {
    final Map<String, dynamic> updated = Map<String, dynamic>.from(task);
    updated['enabled'] = enabled;
    updated.remove('last_run');
    updated.remove('created_at');
    try {
      await ApiClient.saveTask(updated);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.message : '操作失败：$e')),
        );
      }
    }
  }

  Future<void> _delete(Map<String, dynamic> task) async {
    try {
      await ApiClient.deleteTask((task['id'] ?? '').toString());
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.message : '删除失败：$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('定时任务')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addTask,
        icon: const Icon(Icons.add),
        label: const Text('新建'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error.isNotEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(_error, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ],
                ),
              ),
            )
          : _tasks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '还没有定时任务。点右下「新建」，比如每天早上 9 点汇报今日新闻。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kDim),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                itemCount: _tasks.length,
                itemBuilder: (BuildContext context, int index) {
                  final Map<String, dynamic> task = _tasks[index];
                  final bool enabled = task['enabled'] != false;
                  return Card(
                    child: ListTile(
                      title: Text((task['content'] ?? '').toString()),
                      subtitle: Text(
                        '${_describe(task)}${task['last_run'] != null ? ' · 上次 ${task['last_run']}' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Switch(
                            value: enabled,
                            onChanged: (bool v) => unawaited(_toggle(task, v)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => unawaited(_delete(task)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}


/// 服务器 Hermes 模型配置：provider/model/base_url/API Key，
/// 保存后同步到服务器并重启网关。Key 不回显，留空=不改。
class _ModelPreset {
  const _ModelPreset(this.label, this.provider, this.baseUrl, this.model,
      this.note);
  final String label;
  final String provider;
  final String baseUrl;
  final String model;
  final String note;
}

const List<_ModelPreset> _kModelPresets = <_ModelPreset>[
  _ModelPreset('DeepSeek', 'deepseek', 'https://api.deepseek.com/v1',
      'deepseek-flash', '当前在用，便宜'),
  _ModelPreset('OpenRouter（有免费模型）', 'openrouter',
      'https://openrouter.ai/api/v1', '', '模型名填带 :free 的免费模型'),
  _ModelPreset('Groq（免费额度）', 'custom',
      'https://api.groq.com/openai/v1', 'llama-3.3-70b-versatile',
      '免费额度，速度快'),
  _ModelPreset('智谱 GLM', 'zai', 'https://api.z.ai/api/paas/v4', 'glm-5',
      '国内 Key 把地址改成 https://open.bigmodel.cn/api/paas/v4'),
  _ModelPreset('通义千问', 'alibaba-cn',
      'https://dashscope.aliyuncs.com/compatible-mode/v1', 'qwen-plus',
      '阿里云百炼'),
  _ModelPreset('Kimi', 'kimi-coding-cn', 'https://api.moonshot.cn/v1',
      'moonshot-v1-8k', '月之暗面'),
  _ModelPreset('自定义', 'custom', '', '', '任意 OpenAI 兼容接口'),
];

class _ModelConfigPage extends StatefulWidget {
  const _ModelConfigPage({this.serverName = '', this.root, this.auth});
  final String serverName;
  final String? root;
  final String? auth;

  @override
  State<_ModelConfigPage> createState() => _ModelConfigPageState();
}

class _ModelConfigPageState extends State<_ModelConfigPage> {
  final TextEditingController _model = TextEditingController();
  final TextEditingController _baseUrl = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();
  String _provider = 'deepseek';
  String _current = '读取服务器当前配置…';
  String _status = '';
  bool _busy = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _model.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final Map<String, dynamic> d = await ApiClient.fetchModelConfig(root: widget.root, auth: widget.auth);
      if (!mounted) return;
      setState(() {
        _provider = (d['provider'] ?? 'deepseek').toString();
        _model.text = (d['model'] ?? '').toString();
        _baseUrl.text = (d['base_url'] ?? '').toString();
        _current =
            '当前：$_provider / ${_model.text}，API Key ${d['has_key'] == true ? '已设置' : '未设置'}';
        _loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _current = '读不到服务器配置（服务器需支持 /model-config）：$e';
        _loaded = true;
      });
    }
  }

  Map<String, dynamic> get _payload => <String, dynamic>{
        'provider': _provider,
        'model': _model.text.trim(),
        'base_url': _baseUrl.text.trim(),
        if (_apiKey.text.trim().isNotEmpty) 'api_key': _apiKey.text.trim(),
      };

  bool get _valid =>
      _model.text.trim().isNotEmpty && _baseUrl.text.trim().isNotEmpty;

  Future<void> _test() async {
    if (!_valid) {
      setState(() => _status = '先填模型名和接口地址');
      return;
    }
    setState(() {
      _busy = true;
      _status = '服务器测试连接中…';
    });
    try {
      final Map<String, dynamic> d =
          await ApiClient.testModelConfig(_payload, root: widget.root, auth: widget.auth);
      if (!mounted) return;
      setState(() {
        _status = d['ok'] == true
            ? '连接成功：${d['latency_ms']}ms，共 ${d['model_count']} 个模型'
                '${d['model_found'] == true ? '，含所填模型' : '，未找到所填模型（检查模型名）'}'
            : '连接失败：${d['error'] ?? '未知'}'
                '${d['error'] == 'no api key' ? '（先填 API Key）' : ''}';
      });
    } catch (e) {
      if (mounted) setState(() => _status = '测试失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_valid) {
      setState(() => _status = '先填模型名和接口地址');
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('保存并重启网关？'),
        content: Text('切换到 $_provider / ${_model.text.trim()}。'
            '保存后服务器网关会重启，正在跑的任务会中断，约半分钟恢复。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _status = '保存中…';
    });
    try {
      final Map<String, dynamic> d =
          await ApiClient.saveModelConfig(_payload, root: widget.root, auth: widget.auth);
      if (!mounted) return;
      _apiKey.clear();
      setState(() {
        _current =
            '当前：${d['provider']} / ${d['model']}，API Key ${d['has_key'] == true ? '已设置' : '未设置'}';
        _status = '已保存，网关重启中，约半分钟后生效';
      });
    } catch (e) {
      if (mounted) setState(() => _status = '保存失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label,
      {String? hint, bool obscure = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: obscure,
        autocorrect: false,
        enableSuggestions: false,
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.serverName.isEmpty ? '模型配置' : '模型配置 · ${widget.serverName}'),
        backgroundColor: kBg,
        surfaceTintColor: Colors.transparent,
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                Text(_current,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                const Text('改的是服务器上 Hermes 的模型，保存后重启网关生效。'
                    '免费额度服务商填它给的 API Key 即可。'),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _kModelPresets.map((_ModelPreset p) {
                    final bool selected = _provider == p.provider &&
                        _baseUrl.text.trim() == p.baseUrl;
                    return ChoiceChip(
                      label: Text(p.label),
                      selected: selected,
                      onSelected: (_) => setState(() {
                        _provider = p.provider;
                        if (p.baseUrl.isNotEmpty) _baseUrl.text = p.baseUrl;
                        if (p.model.isNotEmpty) _model.text = p.model;
                        _status = p.note;
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                _field(_model, '模型名', hint: '如 deepseek-flash'),
                _field(_baseUrl, '接口地址 base_url',
                    hint: '如 https://api.deepseek.com/v1'),
                _field(_apiKey, 'API Key（留空=不改）', obscure: true),
                if (_status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_status),
                  ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => unawaited(_test()),
                        child: const Text('测试连接'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : () => unawaited(_save()),
                        child: const Text('保存并重启网关'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
