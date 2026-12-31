import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(MaterialApp(theme: ThemeData.dark(), home: const Remote()));

class Remote extends StatefulWidget {
  const Remote({super.key});
  @override
  State<Remote> createState() => _RemoteState();
}

class _RemoteState extends State<Remote> {
  final ip = TextEditingController();
  WebSocket? ws;
  String status = 'টিভির IP লিখে কানেক্ট চাপুন';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance()
        .then((p) => ip.text = p.getString('ip') ?? '');
  }

  void show(String s) {
    if (mounted) setState(() => status = s);
  }

  Future<void> connect() async {
    final host = ip.text.trim();
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token_$host');
    final name = base64Encode(utf8.encode('MyRemote'));
    var url = 'wss://$host:8002/api/v2/channels/samsung.remote.control?name=$name';
    if (token != null) url += '&token=$token';

    // Samsung টিভি নিজের সার্টিফিকেট ব্যবহার করে, তাই শুধু এই IP-কে অনুমতি
    final client = HttpClient()
      ..badCertificateCallback = (cert, h, port) => h == host;

    show('কানেক্ট হচ্ছে... টিভিতে Allow চাপুন');
    try {
      await ws?.close();
      final socket = await WebSocket.connect(url, customClient: client)
          .timeout(const Duration(seconds: 30));
      ws = socket;
      socket.listen((msg) {
        final data = jsonDecode(msg);
        if (data['event'] == 'ms.channel.connect') {
          final t = data['data']?['token'];
          if (t != null) prefs.setString('token_$host', '$t');
          prefs.setString('ip', host);
          show('কানেক্টেড');
        } else if (data['event'] == 'ms.channel.unauthorized') {
          show('টিভি অনুমতি দেয়নি');
        }
      }, onDone: () {
        if (ws == socket) show('সংযোগ বিচ্ছিন্ন');
      });
    } catch (e) {
      show('কানেক্ট হয়নি। IP আর Wi-Fi দেখুন');
    }
  }

  void send(String key) {
    if (ws?.readyState != WebSocket.open) return show('আগে কানেক্ট করুন');
    ws!.add(jsonEncode({
      'method': 'ms.remote.control',
      'params': {
        'Cmd': 'Click',
        'DataOfCmd': key,
        'Option': 'false',
        'TypeOfRemote': 'SendRemoteKey',
      }
    }));
  }

  Widget btn(IconData icon, String key) => IconButton.filledTonal(
      iconSize: 34, onPressed: () => send(key), icon: Icon(icon), tooltip: key);

  Widget line(List<Widget> items) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: items));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Samsung রিমোট')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
              controller: ip,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'টিভির IP, যেমন 192.168.0.10')),
          const SizedBox(height: 8),
          FilledButton(onPressed: connect, child: const Text('কানেক্ট')),
          Text(status, textAlign: TextAlign.center),
          line([btn(Icons.power_settings_new, 'KEY_POWER'), btn(Icons.input, 'KEY_SOURCE')]),
          line([btn(Icons.keyboard_arrow_up, 'KEY_UP')]),
          line([
            btn(Icons.keyboard_arrow_left, 'KEY_LEFT'),
            btn(Icons.check, 'KEY_ENTER'),
            btn(Icons.keyboard_arrow_right, 'KEY_RIGHT'),
          ]),
          line([btn(Icons.keyboard_arrow_down, 'KEY_DOWN')]),
          line([btn(Icons.arrow_back, 'KEY_RETURN'), btn(Icons.home, 'KEY_HOME')]),
          line([
            btn(Icons.volume_down, 'KEY_VOLDOWN'),
            btn(Icons.volume_off, 'KEY_MUTE'),
            btn(Icons.volume_up, 'KEY_VOLUP'),
          ]),
          line([btn(Icons.remove, 'KEY_CHDOWN'), btn(Icons.add, 'KEY_CHUP')]),
        ]),
      );
}
