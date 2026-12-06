import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IPTVApp());
}

class IPTVApp extends StatelessWidget {
  const IPTVApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'IPTV IL',
      theme: ThemeData.dark(useMaterial3: true),
      home: const LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final storage = const FlutterSecureStorage();
  final server = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final saved = await storage.read(key: 'account');
      if (saved != null) {
        final data = jsonDecode(saved);
        server.text = data['server'];
        username.text = data['username'];
        password.text = data['password'];
        await login();
        return;
      }
    } catch (_) {
      error = 'לא ניתן לטעון את פרטי ההתחברות';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> login() async {
    setState(() {
      loading = true;
      error = '';
    });

    try {
      var host = server.text.trim();
      if (!host.startsWith('http://') &&
          !host.startsWith('https://')) {
        host = 'http://$host';
      }
      host = host.replaceAll(RegExp(r'/+$'), '');

      final api = IPTVApi(
        host,
        username.text.trim(),
        password.text,
      );

      final result = await api.get('');
      final auth = result['user_info']['auth'].toString();

      if (auth != '1') {
        throw Exception('Login failed');
      }

      await storage.write(
        key: 'account',
        value: jsonEncode({
          'server': host,
          'username': api.user,
          'password': api.pass,
        }),
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => HomePage(api: api),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        error = 'ההתחברות נכשלה. בדוק פרטים וחיבור לשרת.';
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 420,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: loading
                ? const Center(
                    child: CircularProgressIndicator(),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: [
                      const Icon(Icons.live_tv, size: 72),
                      const Center(
                        child: Text(
                          'IPTV IL',
                          style: TextStyle(fontSize: 32),
                        ),
                      ),
                      TextField(
                        controller: server,
                        decoration: const InputDecoration(
                          labelText: 'Server URL',
                        ),
                      ),
                      TextField(
                        controller: username,
                        decoration: const InputDecoration(
                          labelText: 'Username',
                        ),
                      ),
                      TextField(
                        controller: password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: login,
                        child: const Text('התחברות'),
                      ),
                      Text(error),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class IPTVApi {
  final String host;
  final String user;
  final String pass;

  IPTVApi(this.host, this.user, this.pass);

  Future<dynamic> get(
    String action, [
    Map<String, String> extra = const {},
  ]) async {
    final uri = Uri.parse('$host/player_api.php').replace(
      queryParameters: {
        'username': user,
        'password': pass,
        if (action.isNotEmpty) 'action': action,
        ...extra,
      },
    );

    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 25));

    if (response.statusCode != 200) {
      throw Exception('Server error');
    }

    return jsonDecode(response.body);
  }

  String stream(String type, String id, String ext) {
    return '$host/$type/'
        '${Uri.encodeComponent(user)}/'
        '${Uri.encodeComponent(pass)}/$id.$ext';
  }
}

class HomePage extends StatelessWidget {
  final IPTVApi api;

  const HomePage({super.key, required this.api});

  @override
  Widget build(BuildContext context) {
    final sections = [
      ['ערוצים חיים', 'live'],
      ['סרטים', 'vod'],
      ['סדרות', 'series'],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('IPTV IL'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await const FlutterSecureStorage()
                  .delete(key: 'account');
              if (!context.mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => const LoginPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: Wrap(
          spacing: 20,
          runSpacing: 20,
          children: sections.map((section) {
            return SizedBox(
              width: 220,
              height: 140,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LibraryPage(
                        api: api,
                        type: section[1],
                        title: section[0],
                      ),
                    ),
                  );
                },
                child: Text(
                  section[0],
                  style: const TextStyle(fontSize: 24),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class LibraryPage extends StatefulWidget {
  final IPTVApi api;
  final String type;
  final String title;

  const LibraryPage({
    super.key,
    required this.api,
    required this.type,
    required this.title,
  });

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  List categories = [];
  List streams = [];
  Set<String> hidden = {};
  bool loading = true;
  String error = '';
  String? selected;

  @override
  void initState() {
    super.initState();
    load();
  }

  String get prefKey =>
      'hidden_${widget.api.host}_${widget.api.user}_${widget.type}';

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      hidden = (prefs.getStringList(prefKey) ?? []).toSet();

      categories = await widget.api.get(
        'get_${widget.type}_categories',
      );

      await loadStreams();
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'שגיאה בטעינת הספרייה';
          loading = false;
        });
      }
    }
  }

  Future<void> loadStreams() async {
    setState(() {
      loading = true;
      error = '';
    });

    try {
      final action = widget.type == 'series'
          ? 'get_series'
          : 'get_${widget.type}_streams';

      final result = await widget.api.get(
        action,
        selected == null
            ? {}
            : {'category_id': selected!},
      );

      if (!mounted) return;

      setState(() {
        streams = result;
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'לא ניתן לטעון תוכן';
      });
    }
  }

  Future<void> manageCategories() async {
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('בחירת קטגוריות'),
          content: SizedBox(
            width: 500,
            height: 350,
            child: ListView(
              children: categories.map((c) {
                final id = c['category_id'].toString();

                return CheckboxListTile(
                  title: Text(
                    c['category_name'].toString(),
                  ),
                  value: !hidden.contains(id),
                  onChanged: (value) {
                    update(() {
                      if (value == true) {
                        hidden.remove(id);
                      } else {
                        hidden.add(id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('שמירה'),
            ),
          ],
        ),
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(prefKey, hidden.toList());

    if (!mounted) return;
    setState(() => selected = null);
    await loadStreams();
  }

  @override
  Widget build(BuildContext context) {
    final visible = streams.where((s) {
      return !hidden.contains(s['category_id'].toString());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            onPressed: manageCategories,
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                SizedBox(
                  width: 190,
                  child: ListView(
                    children: [
                      ListTile(
                        title: const Text('הכל'),
                        onTap: () {
                          selected = null;
                          loadStreams();
                        },
                      ),
                      ...categories
                          .where((c) => !hidden.contains(
                              c['category_id'].toString()))
                          .map((c) => ListTile(
                                title: Text(
                                  c['category_name'].toString(),
                                ),
                                onTap: () {
                                  selected =
                                      c['category_id'].toString();
                                  loadStreams();
                                },
                              )),
                    ],
                  ),
                ),
                Expanded(
                  child: error.isNotEmpty
                      ? Center(child: Text(error))
                      : ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final item = visible[i];
                            return ListTile(
                              title: Text(
                                item['name'].toString(),
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        widget.type == 'series'
                                            ? EpisodesPage(
                                                api: widget.api,
                                                series: item,
                                              )
                                            : PlayerPage(
                                                api: widget.api,
                                                type: widget.type,
                                                items: visible,
                                                index: i,
                                              ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class EpisodesPage extends StatelessWidget {
  final IPTVApi api;
  final dynamic series;

  const EpisodesPage({
    super.key,
    required this.api,
    required this.series,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(series['name'].toString()),
      ),
      body: FutureBuilder<dynamic>(
        future: api.get('get_series_info', {
          'series_id': series['series_id'].toString(),
        }),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('שגיאה בטעינת פרקים'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final episodes = snapshot.data['episodes'];

          if (episodes is! Map) {
            return const Center(
              child: Text('אין פרקים זמינים'),
            );
          }

          return ListView(
            children: episodes.entries.map<Widget>((season) {
              final items = List.from(season.value);

              return ExpansionTile(
                title: Text('עונה ${season.key}'),
                children: List.generate(items.length, (i) {
                  return ListTile(
                    title: Text(
                      items[i]['title'].toString(),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlayerPage(
                          api: api,
                          type: 'series',
                          items: items,
                          index: i,
                        ),
                      ),
                    ),
                  );
                }),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}

class PlayerPage extends StatefulWidget {
  final IPTVApi api;
  final String type;
  final List items;
  final int index;

  const PlayerPage({
    super.key,
    required this.api,
    required this.type,
    required this.items,
    required this.index,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? player;
  late int index;
  bool loading = true;
  bool switching = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    index = widget.index;
    play();
  }

  Future<void> play() async {
    if (switching) return;
    switching = true;

    setState(() {
      loading = true;
      error = '';
    });

    final old = player;
    player = null;
    await old?.dispose();

    if (!mounted) return;

    try {
      final item = widget.items[index];

      final type =
          widget.type == 'vod' ? 'movie' : widget.type;

      final id = (item['stream_id'] ?? item['id']).toString();

      final ext = widget.type == 'live'
          ? 'm3u8'
          : (item['container_extension'] ?? 'mp4').toString();

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.api.stream(type, id, ext)),
      );

      player = controller;

      await controller.initialize();
      if (!mounted) return;
      await controller.play();

      if (mounted) setState(() => loading = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'לא ניתן לנגן את השידור';
          loading = false;
        });
      }
    } finally {
      switching = false;
    }
  }

  void change(int direction) {
    if (switching || widget.type != 'live') return;

    index = (index + direction + widget.items.length) %
        widget.items.length;

    play();
  }

  @override
  void dispose() {
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[index];

    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey ==
                LogicalKeyboardKey.arrowRight) {
              change(1);
              return KeyEventResult.handled;
            }

            if (event.logicalKey ==
                LogicalKeyboardKey.arrowLeft) {
              change(-1);
              return KeyEventResult.handled;
            }

            if (event.logicalKey ==
                    LogicalKeyboardKey.select ||
                event.logicalKey ==
                    LogicalKeyboardKey.enter) {
              final p = player;
              if (p != null && p.value.isInitialized) {
                p.value.isPlaying ? p.pause() : p.play();
              }
              return KeyEventResult.handled;
            }
          }

          return KeyEventResult.ignored;
        },
        child: Stack(
          children: [
            Center(
              child: loading
                  ? const CircularProgressIndicator()
                  : error.isNotEmpty
                      ? Text(error)
                      : AspectRatio(
                          aspectRatio:
                              player!.value.aspectRatio,
                          child: VideoPlayer(player!),
                        ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Container(
                padding: const EdgeInsets.all(12),
                color: Colors.black54,
                child: Row(
                  children: [
                    if (widget.type == 'live')
                      IconButton(
                        onPressed: () => change(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    Expanded(
                      child: Text(
                        (item['name'] ??
                                item['title'] ??
                                '')
                            .toString(),
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                    if (widget.type == 'live')
                      IconButton(
                        onPressed: () => change(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
