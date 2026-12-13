class AiConfig {
  const AiConfig({
    required this.baseUrl,
    required this.model,
    required this.apiKey,
    this.workProfile = '',
  });

  final String baseUrl;
  final String model;
  final String apiKey;

  /// 选填，例如「影视摄影、广告拍摄」，用于让生成的日志更贴近本人工作。
  final String workProfile;

  bool get isConfigured =>
      baseUrl.trim().isNotEmpty &&
      model.trim().isNotEmpty &&
      apiKey.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'baseUrl': baseUrl,
    'model': model,
    'apiKey': apiKey,
    'workProfile': workProfile,
  };

  factory AiConfig.fromJson(Map<String, dynamic> json) => AiConfig(
    baseUrl: json['baseUrl'] as String? ?? '',
    model: json['model'] as String? ?? '',
    apiKey: json['apiKey'] as String? ?? '',
    workProfile: json['workProfile'] as String? ?? '',
  );
}

class AiPreset {
  const AiPreset(this.name, this.baseUrl, this.model);

  final String name;
  final String baseUrl;
  final String model;
}

const aiPresets = [
  AiPreset('DeepSeek', 'https://api.deepseek.com/v1', 'deepseek-chat'),
  AiPreset(
    '通义千问',
    'https://dashscope.aliyuncs.com/compatible-mode/v1',
    'qwen-plus',
  ),
  AiPreset('Kimi', 'https://api.moonshot.cn/v1', 'moonshot-v1-8k'),
  AiPreset('自定义', '', ''),
];

AiPreset presetFor(AiConfig? config) {
  if (config == null) return aiPresets.first;
  for (final preset in aiPresets) {
    if (preset.baseUrl.isNotEmpty &&
        preset.baseUrl == config.baseUrl &&
        preset.model == config.model) {
      return preset;
    }
  }
  return aiPresets.last;
}
