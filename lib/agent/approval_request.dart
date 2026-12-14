import 'action_plan.dart';

class ApprovalRequest {
  final ActionPlan plan;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int contextVersion;
  final String actionId;
  final String actionType;
  final String exactTarget;
  final String exactContent;
  final Map<String, String> parameters;
  final String payloadFingerprint;
  final String contextFingerprint;

  const ApprovalRequest({
    required this.plan,
    required this.createdAt,
    required this.expiresAt,
    required this.contextVersion,
    this.actionId = '',
    this.actionType = '',
    this.exactTarget = '',
    this.exactContent = '',
    this.parameters = const {},
    this.payloadFingerprint = '',
    this.contextFingerprint = '',
  });

  bool isValid({
    required DateTime now,
    required int currentContextVersion,
    required ActionPlan currentPlan,
  }) {
    if (now.isAfter(expiresAt)) {
      return false;
    }

    if (now.isBefore(createdAt)) {
      return false;
    }

    if (contextVersion != currentContextVersion) {
      return false;
    }

    if (!plan.requiresApproval) {
      return false;
    }

    final expectedActionType = plan.intent.action.name;
    final expectedTarget =
        plan.intent.targetNote ?? plan.intent.sourceNote ?? '';
    final expectedContent = plan.intent.content ?? '';
    final expectedFingerprint = plan.intent.payloadFingerprint ?? '';

    if (actionType.isNotEmpty && actionType != expectedActionType) {
      return false;
    }
    if (exactTarget.isNotEmpty && exactTarget != expectedTarget) {
      return false;
    }
    if (exactContent.isNotEmpty && exactContent != expectedContent) {
      return false;
    }
    if (payloadFingerprint.isNotEmpty &&
        payloadFingerprint != expectedFingerprint) {
      return false;
    }
    if (contextFingerprint.isNotEmpty &&
        contextFingerprint !=
            '$currentContextVersion:${plan.intent.action.name}') {
      return false;
    }

    if (plan.intent.action != currentPlan.intent.action ||
        plan.intent.sourceNote != currentPlan.intent.sourceNote ||
        plan.intent.targetNote != currentPlan.intent.targetNote ||
        plan.intent.heading != currentPlan.intent.heading ||
        plan.intent.content != currentPlan.intent.content ||
        plan.intent.payloadFingerprint !=
            currentPlan.intent.payloadFingerprint) {
      return false;
    }

    if (plan.steps.length != currentPlan.steps.length) {
      return false;
    }

    for (int i = 0; i < plan.steps.length; i++) {
      if (plan.steps[i] != currentPlan.steps[i]) {
        return false;
      }
    }

    return true;
  }
}
