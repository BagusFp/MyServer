import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

Future<void> main() async {
  final client = SSHClient(
    await SSHSocket.connect(Platform.environment['VPS_HOST']!, 22),
    username: 'root',
    onPasswordRequest: () => Platform.environment['VPS_PASS']!,
    onVerifyHostKey: (_, __) => true,
  );
  await client.authenticated;

  final portText = await client.run(
    "ss -tulpn 2>/dev/null | grep -i opencode | grep -oE '127\\.0\\.0\\.1:[0-9]+' | head -1 | cut -d: -f2",
  );
  final remotePort = int.tryParse(utf8.decode(portText).trim()) ?? 49374;
  final password =
      utf8.decode(await client.run('/root/.opencode/bin/opencode service get password 2>/dev/null')).trim();

  final server = await ServerSocket.bind('127.0.0.1', 0);
  server.listen((socket) async {
    final forward = await client.forwardLocal('127.0.0.1', remotePort);
    socket.listen((data) => forward.sink.add(data), onDone: () => forward.sink.close());
    forward.stream.listen((data) => socket.add(data), onDone: () => socket.close());
  });

  final http = HttpClient();
  final req = await http.openUrl('GET', Uri.parse('http://127.0.0.1:${server.port}/api/model'));
  req.headers.add('Authorization', 'Basic ${base64Encode(utf8.encode('opencode:$password'))}');
  final res = await req.close().timeout(const Duration(seconds: 30));
  final body = await res.transform(utf8.decoder).join();
  stdout.writeln('remotePort=$remotePort HTTP ${res.statusCode} type=${res.headers.contentType?.mimeType}');
  if (res.statusCode == 200) {
    final data = jsonDecode(body)['data'] as List;
    stdout.writeln('models=${data.length}');
    for (final m in data.take(4)) {
      stdout.writeln('${m['providerID']}/${m['id']} - ${m['name']}');
    }
  } else {
    stdout.writeln(body.substring(0, body.length.clamp(0, 200)));
  }
  http.close();
  await server.close();
  client.close();
}
