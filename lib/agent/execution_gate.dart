import 'action_plan.dart';
import 'approval_controller.dart';

class ExecutionGate {
  final Map<String, _ExecutionState> _actionStates = {};

  bool canExecute({
    required ApprovalController approval,
    required ActionPlan currentPlan,
    required int currentContextVersion,
  }) {
    final request = approval.request;
    if (approval.status == ApprovalStatus.approved &&
        request != null &&
        DateTime.now().isAfter(request.expiresAt)) {
      approval.checkExpiry();
      return false;
    }

    if (approval.status != ApprovalStatus.approved) {
      return false;
    }

    if (request == null) {
      return false;
    }

    // Validate expiry, context and exact action again.
    final valid = request.isValid(
      now: DateTime.now(),
      currentContextVersion: currentContextVersion,
      currentPlan: currentPlan,
    );

    if (!valid) {
      return false;
    }

    if (!currentPlan.requiresApproval) {
      return false;
    }

    final actionId = request.actionId.isNotEmpty
        ? request.actionId
        : '${request.createdAt.microsecondsSinceEpoch}:'
              '${currentPlan.intent.action.name}';

    final state = _actionStates[actionId];
    if (state != null) {
      return false;
    }

    if (!approval.beginExecution()) {
      return false;
    }
    _actionStates[actionId] = _ExecutionState.executing;

    return true;
  }

  bool complete({required ApprovalController approval}) {
    final request = approval.request;
    if (request == null || approval.status != ApprovalStatus.executing) {
      return false;
    }

    final actionId = request.actionId.isNotEmpty
        ? request.actionId
        : '${request.createdAt.microsecondsSinceEpoch}:'
              '${request.plan.intent.action.name}';

    if (_actionStates[actionId] != _ExecutionState.executing) {
      return false;
    }
    if (!approval.complete()) {
      return false;
    }
    _actionStates[actionId] = _ExecutionState.completed;
    return true;
  }

  bool fail({required ApprovalController approval}) {
    final request = approval.request;
    if (request == null || approval.status != ApprovalStatus.executing) {
      return false;
    }

    final actionId = request.actionId.isNotEmpty
        ? request.actionId
        : '${request.createdAt.microsecondsSinceEpoch}:'
              '${request.plan.intent.action.name}';

    if (_actionStates[actionId] != _ExecutionState.executing) {
      return false;
    }
    if (!approval.fail()) {
      return false;
    }
    _actionStates[actionId] = _ExecutionState.failed;
    return true;
  }
}

enum _ExecutionState { executing, completed, failed }
