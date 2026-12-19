import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/app_loading.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/choice_pill.dart';
import 'ai_config.dart';
import 'ai_providers.dart';

class AiSettingsPage extends ConsumerStatefulWidget {
  const AiSettingsPage({super.key});

  @override
  ConsumerState<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends ConsumerState<AiSettingsPage> {
  final _baseUrl = TextEditingController();
  final _model = TextEditingController();
  final _apiKey = TextEditingController();
  final _workProfile = TextEditingController();
  int _presetIndex = 0;
  bool _initialized = false;
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    _workProfile.dispose();
    super.dispose();
  }

  void _applyPreset(int index) {
    setState(() {
      _presetIndex = index;
      final preset = aiPresets[index];
      if (preset.baseUrl.isNotEmpty) {
        _baseUrl.text = preset.baseUrl;
        _model.text = preset.model;
      }
    });
  }

  Future<void> _save() async {
    final baseUrl = _baseUrl.text.trim();
    final model = _model.text.trim();
    final apiKey = _apiKey.text.trim();

    if (!baseUrl.startsWith('http')) {
      setState(() => _error = '接口地址需要以 http 开头');
      return;
    }
    if (model.isEmpty) {
      setState(() => _error = '请填写模型名称');
      return;
    }
    if (apiKey.isEmpty) {
      setState(() => _error = '请填写 API Key');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    await ref
        .read(aiConfigProvider.notifier)
        .save(
          AiConfig(
            baseUrl: baseUrl,
            model: model,
            apiKey: apiKey,
            workProfile: _workProfile.text.trim(),
          ),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    showAppToast(context, 'AI 配置已保存', tone: AppToastTone.success);
    Navigator.of(context).pop();
  }

  Future<void> _clear() async {
    await ref.read(aiConfigProvider.notifier).clear();
    if (!mounted) return;
    setState(() {
      _apiKey.clear();
      _workProfile.clear();
      _presetIndex = 0;
      _baseUrl.text = aiPresets.first.baseUrl;
      _model.text = aiPresets.first.model;
    });
    showAppToast(context, '已清除 AI 配置', tone: AppToastTone.success);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final configAsync = ref.watch(aiConfigProvider);
    final config = configAsync.value;

    if (!_initialized && !configAsync.isLoading) {
      _initialized = true;
      final preset = presetFor(config);
      _presetIndex = aiPresets.indexOf(preset);
      _baseUrl.text = config?.baseUrl ?? preset.baseUrl;
      _model.text = config?.model ?? preset.model;
      _apiKey.text = config?.apiKey ?? '';
      _workProfile.text = config?.workProfile ?? '';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('AI 设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            '用于「关键词生成日志」。Key 只保存在本机安全存储，调用时直接发送给你选择的服务商。',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const AppSectionLabel('服务商'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < aiPresets.length; i++)
                _presetChip(i, aiPresets[i].name),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            key: const Key('ai_base_url'),
            controller: _baseUrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: '接口地址'),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('ai_model'),
            controller: _model,
            decoration: const InputDecoration(labelText: '模型名称'),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('ai_api_key'),
            controller: _apiKey,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: 'API Key',
              suffixIcon: IconButton(
                tooltip: _obscure ? '显示' : '隐藏',
                icon: Icon(
                  _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 20,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('ai_work_profile'),
            controller: _workProfile,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: '我的工作（选填）',
              hintText: '例如：摄影、设计、咨询',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(
              _error!,
              style: TextStyle(fontSize: 13, color: scheme.error),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('ai_save'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? AppSpinner(size: 20, color: scheme.onPrimary)
                : const Text('保存'),
          ),
          if (config != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('ai_clear'),
              onPressed: _saving ? null : _clear,
              child: const Text('清除配置'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _presetChip(int index, String label) {
    return ChoicePill(
      key: ValueKey('ai_preset_$index'),
      label: label,
      selected: _presetIndex == index,
      onTap: () => _applyPreset(index),
    );
  }
}
