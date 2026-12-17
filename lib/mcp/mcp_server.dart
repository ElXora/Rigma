import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// A tool exposed to AI clients. [permission] is one of: read, edit, export.
class McpTool {
  final String name;
  final String description;
  final String permission;
  final Map<String, dynamic> inputSchema;
  const McpTool(this.name, this.description, this.permission, this.inputSchema);

  Map<String, dynamic> toJson() => {'name': name, 'description': description, 'inputSchema': inputSchema};
}

abstract class McpBackend {
  List<McpTool> get tools;

  /// Runs a tool. Throw [ArgumentError] / [StateError] with a readable message to report a failure to the client.
  Future<Object?> call(String tool, Map<String, dynamic> args);
}

class McpLog {
  final DateTime time;
  final String method;
  final String? tool;
  final bool ok;
  final String detail;
  McpLog(this.time, this.method, this.tool, this.ok, this.detail);
}

const String kMcpServerName = 'rigma';
const String kMcpServerVersion = '1.0.0';
const List<String> kMcpVersions = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05'];

/// MCP server over Streamable HTTP (JSON responses, stateless). Protected by a bearer token.
class McpServer {
  final McpBackend backend;
  final String Function() tokenProvider;
  final bool Function(String permission) isAllowed;
  McpServer({required this.backend, required this.tokenProvider, required this.isAllowed});

  HttpServer? _http;
  final List<McpLog> log = [];
  final List<void Function()> _listeners = [];
  DateTime? lastClientAt;
  String? clientName;
  int requestCount = 0;

  bool get running => _http != null;
  int? get port => _http?.port;

  /// "Connected" only while an authorized client has talked to us recently.
  String get status {
    if (!running) return 'Stopped';
    final t = lastClientAt;
    if (t != null && DateTime.now().difference(t).inMinutes < 5) return 'Connected${clientName == null ? '' : ': $clientName'}';
    return 'Listening, no client yet';
  }

  void addListener(void Function() l) => _listeners.add(l);
  void removeListener(void Function() l) => _listeners.remove(l);
  void _notify() {
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  static String generateToken() {
    final r = Random.secure();
    final bytes = List<int>.generate(24, (_) => r.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<void> start(int port) async {
    if (_http != null) return;
    _http = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _http!.listen(_handle, onError: (_) {});
    _notify();
  }

  Future<void> stop() async {
    final s = _http;
    _http = null;
    await s?.close(force: true);
    _notify();
  }

  Future<List<String>> urls() async {
    final p = port;
    if (p == null) return [];
    final res = <String>[];
    try {
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false)) {
        for (final a in i.addresses) {
          res.add('http://${a.address}:$p/mcp');
        }
      }
    } catch (_) {}
    return res;
  }

  void _add(String method, String? tool, bool ok, String detail) {
    log.insert(0, McpLog(DateTime.now(), method, tool, ok, detail));
    if (log.length > 100) log.removeRange(100, log.length);
    _notify();
  }

  bool _originOk(String origin) {
    final u = Uri.tryParse(origin);
    final h = u?.host ?? '';
    return h == 'localhost' || h == '127.0.0.1' || RegExp(r'^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)').hasMatch(h);
  }

  bool _authorized(HttpRequest r) {
    final h = r.headers.value('authorization') ?? '';
    if (!h.toLowerCase().startsWith('bearer ')) return false;
    final given = h.substring(7).trim();
    final want = tokenProvider();
    if (given.length != want.length) return false;
    var diff = 0;
    for (var i = 0; i < given.length; i++) {
      diff |= given.codeUnitAt(i) ^ want.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> _send(HttpResponse res, int status, {Object? json, String? text}) async {
    res.statusCode = status;
    res.headers.set('Access-Control-Allow-Origin', '*');
    res.headers.set('Access-Control-Allow-Headers', 'authorization, content-type, mcp-protocol-version, mcp-session-id');
    res.headers.set('Access-Control-Allow-Methods', 'POST, DELETE, OPTIONS');
    if (json != null) {
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(json));
    } else if (text != null) {
      res.headers.contentType = ContentType.text;
      res.write(text);
    }
    await res.close();
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.method == 'OPTIONS') return await _send(res, 204);
      final path = req.uri.path;
      if (req.method == 'GET' && (path == '/' || path == '/health')) {
        return await _send(res, 200, text: 'Rigma MCP server is running. Endpoint: /mcp (POST, Bearer token).');
      }
      if (path != '/mcp') return await _send(res, 404, text: 'Not found');
      final origin = req.headers.value('origin');
      if (origin != null && !_originOk(origin)) return await _send(res, 403, text: 'Origin not allowed');
      if (!_authorized(req)) {
        res.headers.set('WWW-Authenticate', 'Bearer realm="rigma"');
        _add('auth', null, false, 'Rejected a request with a missing or wrong token');
        return await _send(res, 401, text: 'Unauthorized: send "Authorization: Bearer <token>".');
      }
      lastClientAt = DateTime.now();
      if (req.method == 'DELETE') return await _send(res, 204);
      if (req.method != 'POST') {
        res.headers.set('Allow', 'POST, DELETE, OPTIONS');
        return await _send(res, 405, text: 'Use POST');
      }
      if (req.contentLength > 2 * 1024 * 1024) return await _send(res, 413, text: 'Request too large');
      final body = await utf8.decoder.bind(req).join();
      Object? parsed;
      try {
        parsed = jsonDecode(body);
      } catch (_) {
        return await _send(res, 400, json: _error(null, -32700, 'Parse error'));
      }
      requestCount++;
      if (parsed is List) {
        final out = <Object>[];
        for (final m in parsed) {
          final r = await _dispatch(m);
          if (r != null) out.add(r);
        }
        return out.isEmpty ? await _send(res, 202) : await _send(res, 200, json: out);
      }
      final r = await _dispatch(parsed);
      return r == null ? await _send(res, 202) : await _send(res, 200, json: r);
    } catch (e) {
      try {
        await _send(res, 500, json: _error(null, -32603, 'Internal error: $e'));
      } catch (_) {}
    }
  }

  Map<String, dynamic> _error(Object? id, int code, String message) => {
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': code, 'message': message},
      };

  Future<Map<String, dynamic>?> _dispatch(Object? msg) async {
    if (msg is! Map || msg['jsonrpc'] != '2.0' || msg['method'] is! String) {
      return _error(msg is Map ? msg['id'] : null, -32600, 'Invalid Request');
    }
    final id = msg['id'];
    final method = msg['method'] as String;
    final params = (msg['params'] is Map) ? Map<String, dynamic>.from(msg['params'] as Map) : <String, dynamic>{};
    final isNotification = !msg.containsKey('id');

    switch (method) {
      case 'initialize':
        final want = params['protocolVersion'];
        final version = kMcpVersions.contains(want) ? want as String : kMcpVersions.first;
        final info = params['clientInfo'];
        if (info is Map && info['name'] is String) clientName = info['name'] as String;
        _add('initialize', null, true, 'Client ${clientName ?? 'unknown'} connected (protocol $version)');
        return {
          'jsonrpc': '2.0',
          'id': id,
          'result': {
            'protocolVersion': version,
            'capabilities': {'tools': {'listChanged': false}},
            'serverInfo': {'name': kMcpServerName, 'version': kMcpServerVersion},
            'instructions': 'Rigma is a mobile game UI editor. Use list_projects/get_design first, then add_element/update_element. '
                'Colors are "#RRGGBB". Coordinates are canvas pixels with (0,0) at the top-left.',
          },
        };
      case 'ping':
        return isNotification ? null : {'jsonrpc': '2.0', 'id': id, 'result': {}};
      case 'tools/list':
        _add('tools/list', null, true, '${backend.tools.length} tools');
        return {
          'jsonrpc': '2.0',
          'id': id,
          'result': {'tools': backend.tools.map((t) => t.toJson()).toList()},
        };
      case 'tools/call':
        return await _callTool(id, params);
      default:
        if (isNotification || method.startsWith('notifications/')) return null;
        return _error(id, -32601, 'Method not found: $method');
    }
  }

  Future<Map<String, dynamic>> _callTool(Object? id, Map<String, dynamic> params) async {
    final name = params['name'];
    final matches = backend.tools.where((t) => t.name == name).toList();
    if (matches.isEmpty) {
      _add('tools/call', '$name', false, 'Unknown tool');
      return _error(id, -32602, 'Unknown tool: $name');
    }
    final tool = matches.first;
    Map<String, dynamic> toolResult(String text, bool isError, [Object? structured]) => {
          'jsonrpc': '2.0',
          'id': id,
          'result': {
            'content': [
              {'type': 'text', 'text': text},
            ],
            if (structured is Map) 'structuredContent': structured,
            'isError': isError,
          },
        };
    if (!isAllowed(tool.permission)) {
      _add('tools/call', tool.name, false, 'Blocked: "${tool.permission}" access is turned off');
      return toolResult('The "${tool.permission}" permission is turned off in Rigma (More > MCP). Ask the user to enable it.', true);
    }
    final args = (params['arguments'] is Map) ? Map<String, dynamic>.from(params['arguments'] as Map) : <String, dynamic>{};
    try {
      final out = await backend.call(tool.name, args);
      _add('tools/call', tool.name, true, 'OK');
      return toolResult(const JsonEncoder.withIndent('  ').convert(out), false, out);
    } on ArgumentError catch (e) {
      _add('tools/call', tool.name, false, '${e.message}');
      return toolResult('${e.message}', true);
    } on StateError catch (e) {
      _add('tools/call', tool.name, false, e.message);
      return toolResult(e.message, true);
    } catch (e) {
      _add('tools/call', tool.name, false, '$e');
      return toolResult('Tool failed: $e', true);
    }
  }

  /// Sends real requests to this server over the network stack to prove it works. Returns a human-readable result.
  Future<String> selfTest() async {
    final p = port;
    if (p == null) return 'The server is not running.';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      Future<Map<String, dynamic>> post(Map<String, dynamic> body, {String? token}) async {
        final req = await client.postUrl(Uri.parse('http://127.0.0.1:$p/mcp'));
        req.headers.contentType = ContentType.json;
        if (token != null) req.headers.set('authorization', 'Bearer $token');
        req.write(jsonEncode(body));
        final r = await req.close();
        final text = await utf8.decoder.bind(r).join();
        if (r.statusCode != 200) throw StateError('HTTP ${r.statusCode}');
        return jsonDecode(text) as Map<String, dynamic>;
      }

      final init = await post({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': kMcpVersions.first, 'capabilities': {}, 'clientInfo': {'name': 'Rigma self-test', 'version': '1'}},
      }, token: tokenProvider());
      final tools = await post({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}, token: tokenProvider());
      final n = ((tools['result'] as Map)['tools'] as List).length;
      clientName = null;
      return 'OK: initialize succeeded (protocol ${(init['result'] as Map)['protocolVersion']}) and ${n} tools were listed.';
    } catch (e) {
      return 'Failed: $e';
    } finally {
      client.close(force: true);
    }
  }
}
