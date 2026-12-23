import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../../core/services/agronomic_advisory_service.dart';
import '../../../core/state/smart_soil_scope.dart';
import '../../../data/models/weather_forecast_model.dart';
import '../view_models/ai_chat_view_model.dart';

/// Conversational Agronomic AI Chatbot Screen ("Ask AI / Aksara").
/// Also hosts Sprint 9 structured Soil Analyst & Weather Planner agent cards.
class AgronomicChatScreen extends StatefulWidget {
  const AgronomicChatScreen({super.key});

  @override
  State<AgronomicChatScreen> createState() => _AgronomicChatScreenState();
}

class _AgronomicChatScreenState extends State<AgronomicChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send(AiChatViewModel vm, SmartSoilScope scope) {
    final text = _controller.text;
    if (text.trim().isNotEmpty) {
      vm.sendMessage(text, currentSoil: scope.dashboard.reading);
      _controller.clear();
      Future.delayed(const Duration(milliseconds: 200), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    final lang = scope.language;
    final isHindi = lang.currentLocale == 'hi';
    final chatVm = scope.chat;

    final insights = chatVm.latestAgentInsights ??
        const AgronomicAdvisoryService().buildAgentInsights(
          reading: scope.dashboard.reading,
          weather: scope.weather.forecast,
          topCrop: scope.cropVm.top3Crops.isNotEmpty
              ? scope.cropVm.top3Crops.first
              : null,
        );

    return Column(
      children: [
        _buildMultiAgentBanner(scope, chatVm, insights, isHindi),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: Colors.white,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildPromptChip(chatVm, scope, lang.tr('chip_fungal')),
                const SizedBox(width: 8),
                _buildPromptChip(chatVm, scope, lang.tr('chip_npk')),
                const SizedBox(width: 8),
                _buildPromptChip(chatVm, scope, lang.tr('chip_moisture')),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.all(16),
            itemCount: chatVm.messages.length,
            itemBuilder: (context, index) {
              final msg = chatVm.messages[index];
              return _buildChatBubble(msg);
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                offset: const Offset(0, -2),
                blurRadius: 6,
              ),
            ],
          ),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    onSubmitted: (_) => _send(chatVm, scope),
                    decoration: InputDecoration(
                      hintText: lang.tr('chat_placeholder'),
                      hintStyle: const TextStyle(fontSize: 13, color: SmartSoilTheme.textMuted),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      filled: true,
                      fillColor: SmartSoilTheme.creamBackground,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: SmartSoilTheme.forestGreen,
                  radius: 20,
                  child: IconButton(
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                    onPressed: () => _send(chatVm, scope),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMultiAgentBanner(
    SmartSoilScope scope,
    AiChatViewModel chatVm,
    MultiAgentInsightBundle insights,
    bool isHindi,
  ) {
    final weatherColor =
        insights.weatherPlanner.riskLevel == WeatherRiskLevel.high
            ? AppTheme.statusCritical
            : insights.weatherPlanner.riskLevel == WeatherRiskLevel.moderate
                ? AppTheme.statusWarning
                : AppTheme.statusOptimal;

    return Container(
      color: SmartSoilTheme.creamBackground,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isHindi
                    ? 'मल्टी-एजेंट अंतर्दृष्टि (${insights.topCropName})'
                    : 'Multi-Agent Insights (${insights.topCropName})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: SmartSoilTheme.textDark,
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  chatVm.refreshAgentInsights(
                    soil: scope.dashboard.reading,
                    weather: scope.weather.forecast,
                    topCrop: scope.cropVm.top3Crops.isNotEmpty
                        ? scope.cropVm.top3Crops.first
                        : null,
                    locale: isHindi ? 'hi' : 'en',
                  );
                },
                icon: const Icon(Icons.auto_awesome, size: 14),
                label: Text(
                  isHindi ? 'रीफ़्रेश' : 'Refresh Agents',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _agentMiniCard(
                  title: isHindi ? 'मृदा विश्लेषक एजेंट' : 'Soil Analyst Agent',
                  badge: '${insights.soilAnalyst.healthScore}/100',
                  body: (isHindi
                              ? insights.soilAnalyst.findingsHi
                              : insights.soilAnalyst.findingsEn)
                          .isNotEmpty
                      ? (isHindi
                          ? insights.soilAnalyst.findingsHi.first
                          : insights.soilAnalyst.findingsEn.first)
                      : (isHindi
                          ? insights.soilAnalyst.statusHi
                          : insights.soilAnalyst.statusEn),
                  color: SmartSoilTheme.forestGreen,
                  onTap: () => _showAgentDetailsSheet(
                    context,
                    insights,
                    isHindi,
                    isSoilAgent: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _agentMiniCard(
                  title: isHindi ? 'मौसम योजना एजेंट' : 'Weather Planner Agent',
                  badge: insights.weatherPlanner.riskLevel.name.toUpperCase(),
                  body: isHindi
                      ? insights.weatherPlanner.outlookHi
                      : insights.weatherPlanner.outlookEn,
                  color: weatherColor,
                  onTap: () => _showAgentDetailsSheet(
                    context,
                    insights,
                    isHindi,
                    isSoilAgent: false,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAgentDetailsSheet(
    BuildContext context,
    MultiAgentInsightBundle insights,
    bool isHindi, {
    required bool isSoilAgent,
  }) {
    final title = isSoilAgent
        ? (isHindi ? 'मृदा विश्लेषक एजेंट रिपोर्ट' : 'Soil Analyst Agent Report')
        : (isHindi ? 'मौसम योजना एजेंट रिपोर्ट' : 'Weather Planner Agent Report');

    final findings = isSoilAgent
        ? (isHindi
            ? insights.soilAnalyst.findingsHi
            : insights.soilAnalyst.findingsEn)
        : [
            isHindi
                ? insights.weatherPlanner.outlookHi
                : insights.weatherPlanner.outlookEn,
            isHindi
                ? insights.weatherPlanner.windowAdviceHi
                : insights.weatherPlanner.windowAdviceEn,
          ];

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: SmartSoilTheme.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isSoilAgent
                  ? (isHindi
                      ? insights.soilAnalyst.statusHi
                      : insights.soilAnalyst.statusEn)
                  : 'Crop: ${insights.topCropName} • Risk: ${insights.weatherPlanner.riskLevel.name.toUpperCase()}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: SmartSoilTheme.forestGreen,
              ),
            ),
            const SizedBox(height: 12),
            ...findings.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: SmartSoilTheme.forestGreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        f,
                        style: const TextStyle(
                          fontSize: 13,
                          color: SmartSoilTheme.textDark,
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
    );
  }

  Widget _agentMiniCard({
    required String title,
    required String badge,
    required String body,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                  Text(
                    badge,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: SmartSoilTheme.textDark,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPromptChip(AiChatViewModel vm, SmartSoilScope scope, String text) {
    return ActionChip(
      label: Text(text),
      labelStyle: const TextStyle(fontSize: 11, color: SmartSoilTheme.forestGreen, fontWeight: FontWeight.bold),
      backgroundColor: SmartSoilTheme.forestGreen.withOpacity(0.08),
      onPressed: () => vm.sendMessage(text, currentSoil: scope.dashboard.reading),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  Widget _buildChatBubble(ChatMessage msg) {
    final isUser = msg.isUser;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            const CircleAvatar(
              backgroundColor: SmartSoilTheme.forestGreen,
              radius: 14,
              child: Icon(Icons.smart_toy_rounded, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser ? SmartSoilTheme.forestGreen : Colors.white,
                borderRadius: BorderRadius.circular(16).copyWith(
                  bottomRight: isUser ? const Radius.circular(0) : const Radius.circular(16),
                  bottomLeft: !isUser ? const Radius.circular(0) : const Radius.circular(16),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                msg.text,
                style: TextStyle(
                  fontSize: 13,
                  color: isUser ? Colors.white : SmartSoilTheme.textDark,
                  height: 1.35,
                ),
              ),
            ),
          ),
          if (isUser) const SizedBox(width: 24),
        ],
      ),
    );
  }
}
