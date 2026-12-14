import 'action_plan.dart';
import 'approval_request.dart';

enum ApprovalStatus {
  pending,
  approved,
  rejected,
  expired,
  cancelled,
  executing,
  completed,
  failed,
  invalid,
}

class ApprovalController {
  ApprovalStatus status = ApprovalStatus.pending;

  ApprovalRequest? request;

  static int _nextActionId = 0;

  static String _generateActionId() {
    _nextActionId++;
    return '${DateTime.now().microsecondsSinceEpoch}-$_nextActionId';
  }

  void createRequest({required ActionPlan plan, required int contextVersion}) {
    if (request != null) {
      if (status == ApprovalStatus.pending ||
          status == ApprovalStatus.executing) {
        return;
      }
      if (status == ApprovalStatus.approved) {
        status = ApprovalStatus.cancelled;
      }
    }

    status = ApprovalStatus.pending;

    final now = DateTime.now();

    request = ApprovalRequest(
      plan: plan,
      createdAt: now,
      expiresAt: now.add(const Duration(minutes: 2)),
      contextVersion: contextVersion,
      actionId: _generateActionId(),
      actionType: plan.intent.action.name,
      exactTarget: plan.intent.targetNote ?? plan.intent.sourceNote ?? '',
      exactContent: plan.intent.content ?? '',
      parameters: <String, String>{
        'sourceNote': plan.intent.sourceNote ?? '',
        'targetNote': plan.intent.targetNote ?? '',
        'heading': plan.intent.heading ?? '',
        'content': plan.intent.content ?? '',
      },
      payloadFingerprint: plan.intent.payloadFingerprint ?? '',
      contextFingerprint: '$contextVersion:${plan.intent.action.name}',
    );
  }

  ApprovalStatus approve({
    required ActionPlan currentPlan,
    required int currentContextVersion,
  }) {
    final currentRequest = request;

    if (status != ApprovalStatus.pending || currentRequest == null) {
      return status;
    }

    final valid = currentRequest.isValid(
      now: DateTime.now(),
      currentContextVersion: currentContextVersion,
      currentPlan: currentPlan,
    );

    if (!valid) {
      if (DateTime.now().isAfter(currentRequest.expiresAt)) {
        status = ApprovalStatus.expired;
      } else {
        status = ApprovalStatus.invalid;
      }
      return status;
    }

    status = ApprovalStatus.approved;
    return status;
  }

  void reject() {
    if (status == ApprovalStatus.pending) {
      status = ApprovalStatus.rejected;
    }
  }

  bool cancel() {
    if (status == ApprovalStatus.pending || status == ApprovalStatus.approved) {
      status = ApprovalStatus.cancelled;
      return true;
    }
    return false;
  }

  bool beginExecution() {
    if (status != ApprovalStatus.approved) {
      return false;
    }
    status = ApprovalStatus.executing;
    return true;
  }

  bool complete() {
    if (status != ApprovalStatus.executing) {
      return false;
    }
    status = ApprovalStatus.completed;
    return true;
  }

  bool fail() {
    if (status != ApprovalStatus.executing) {
      return false;
    }
    status = ApprovalStatus.failed;
    return true;
  }

  void checkExpiry() {
    if ((status != ApprovalStatus.pending &&
            status != ApprovalStatus.approved &&
            status != ApprovalStatus.executing) ||
        request == null) {
      return;
    }

    if (DateTime.now().isAfter(request!.expiresAt)) {
      status = ApprovalStatus.expired;
    }
  }
}
