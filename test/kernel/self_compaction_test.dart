import 'dart:convert';
import 'dart:io';

import 'package:bao_agent/bao_agent.dart' show SessionStore;
import 'package:baocode/chat/chat_models.dart';
import 'package:baocode/kernel/agent_kernel.dart';
import 'package:baocode/kernel/claude_code/claude_code_kernel.dart';
import 'package:baocode/kernel/claude_code/claude_code_transport.dart';
import 'package:baocode/kernel/kernel_event.dart';
import 'package:baocode/kernel/kernel_types.dart';
import 'package:baocode/kernel/mock/mock_kernels.dart';
import 'package:baocode/models/model_provider.dart';
import 'package:baocode/models/model_providers.dart';
import 'package:baocode/models/model_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

import '../kernel_test.dart' show FakeCli;
import '../models/proxy/model_proxy_test.dart' show FakeUpstream;

void main() {
  late FakeUpstream upstream;
  late Directory dir;
  late String path;

  setUp(() async {
    HttpOverrides.global = null;
    upstream = await FakeUpstream.start();
    ModelProviders.current = ModelProviders.memory(
      providers: [
        ModelProvider(
          id: 'ds',
          name: 'DeepSeek',
          protocol: ProviderProtocol.openaiChat,
          baseUrl: upstream.base,
          models: const [ProviderModel(id: 'deepseek-v4.1-flash')],
        ),
      ],
    );
    await ModelProviders.current.setCompactionModel('@ds/deepseek-v4.1-flash');
    dir = Directory.systemTemp.createTempSync('self-compaction');
    path = '${dir.path}/s1.jsonl';
    final shared = {'sessionId': 's1', 'cwd': '/p', 'isSidechain': false};
    File(path).writeAsStringSync(
      '${[
        {
          ...shared,
          'type': 'user',
          'uuid': 'u1',
          'parentUuid': null,
          'message': {'role': 'user', 'content': 'Build the thing'},
        },
        {
          ...shared,
          'type': 'assistant',
          'uuid': 'a1',
          'parentUuid': 'u1',
          'message': {
            'id': 'm1',
            'role': 'assistant',
            'content': [
              {'type': 'text', 'text': 'Built it'},
            ],
          },
        },
      ].map(jsonEncode).join('\n')}\n',
    );
  });

  tearDown(() async {
    await stopModelProxy();
    await upstream.close();
    dir.deleteSync(recursive: true);
    ModelProviders.current = ModelProviders.memory();
  });

  String chunk(Map<String, Object?> delta) =>
      'data: ${jsonEncode({
        'id': 'c1',
        'object': 'chat.completion.chunk',
        'created': 1,
        'model': 'deepseek-v4.1-flash',
        'choices': [
          {'index': 0, 'delta': delta, 'finish_reason': null},
        ],
      })}';

  test('/compact is done with the model picked, its progress live', () async {
    upstream.reply = (_) => (
      200,
      [
        chunk({'reasoning_content': 'Thinking it over'}),
        '',
        chunk({'content': '<summary>The thing is built</summary>'}),
        '',
        'data: [DONE]',
        '',
      ],
    );
    final cli = FakeCli();
    final launches = <ClaudeLaunch>[];
    final kernel = ClaudeCodeKernel(
      MockKernels.claudeCode,
      const KernelContext(cwd: '/p'),
      start: (launch) async {
        launches.add(launch);
        return cli;
      },
      compactionSource: (id) async => (
        path: path,
        messages: SessionStore.resume(
          sessionId: id,
          cwd: '/p',
          file: path,
          persist: false,
        ).apiMessages(),
      ),
    );
    addTearDown(kernel.dispose);
    final events = <KernelEvent>[];
    kernel.events.listen(events.add);
    kernel.prepare();
    await pumpUntil(() => launches.isNotEmpty);
    cli.push({'type': 'system', 'subtype': 'init', 'session_id': 's1'});
    await Future<void>.delayed(Duration.zero);
    expect(launches.first.compactsItself, isFalse);

    kernel.send(const KernelTurn(id: 'c1', text: '/compact'));
    await pumpUntil(
      () => events.any((e) => e is TurnEnded && e.turnId == 'c1'),
    );

    // Not the CLI's to do.
    expect(cli.users.where((m) => jsonEncode(m).contains('/compact')), isEmpty);
    expect(
      events.whereType<ActivityReported>().map((e) => e.activity?.kind),
      contains(KernelActivityKind.compacting),
    );
    final progress = events.whereType<OutputReported>().toList();
    expect(progress, isNotEmpty);
    expect(progress.last.output.tokens, greaterThan(0));
    final notice = events
        .whereType<ItemUpserted>()
        .map((e) => e.item)
        .whereType<NoticeItem>()
        .single;
    final (_, info) = ModelProviders.current.resolve(
      ModelProviders.current.compactionModel,
    )!;
    expect(notice.compaction?.model, info.displayName);
    expect(notice.compaction?.auto, isFalse);
    expect(File(path).readAsStringSync(), contains('The thing is built'));
    // DeepSeek asked, the conversation in it.
    final asked = jsonEncode(upstream.requests.single.body);
    expect(asked, contains('deepseek-v4.1-flash'));
    expect(asked, contains('Build the thing'));
  });
}

Future<void> pumpUntil(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue);
}
