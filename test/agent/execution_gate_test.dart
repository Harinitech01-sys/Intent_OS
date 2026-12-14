
import 'package:flutter_test/flutter_test.dart';

import 'package:intentos/agent/agent_intent.dart';
import 'package:intentos/agent/action_plan.dart';
import 'package:intentos/agent/approval_controller.dart';
import 'package:intentos/agent/approval_request.dart';
import 'package:intentos/agent/execution_gate.dart';
import 'package:intentos/agent/intent_parser.dart';

void main() {
  late IntentParser parser;
  late ActionPlanner planner;
  late ApprovalController approval;
  late ExecutionGate gate;
  late ActionPlan plan;

  const command =
      'copy Python notes and paste it into Note 4 below heading Functions';

  setUp(() {
    parser = IntentParser();
    planner = ActionPlanner();
    approval = ApprovalController();
    gate = ExecutionGate();

    final intent = parser.parse(command);
    plan = planner.createPlan(intent);
  });

  test('Blocks execution without approval', () {
    final allowed = gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 1,
    );

    expect(allowed, false);
  });

  test('Allows a valid approved action once', () {
    approval.createRequest(
      plan: plan,
      contextVersion: 1,
    );

    approval.approve(
      currentPlan: plan,
      currentContextVersion: 1,
    );

    final allowed = gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 1,
    );

    expect(allowed, true);
  });

  test('Blocks replay of an approved action', () {
    approval.createRequest(
      plan: plan,
      contextVersion: 1,
    );

    approval.approve(
      currentPlan: plan,
      currentContextVersion: 1,
    );

    gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 1,
    );

    final secondAttempt = gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 1,
    );

    expect(secondAttempt, false);
  });

  test('Blocks execution when context changes', () {
    approval.createRequest(
      plan: plan,
      contextVersion: 1,
    );

    approval.approve(
      currentPlan: plan,
      currentContextVersion: 1,
    );

    final allowed = gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 2,
    );

    expect(allowed, false);
  });

  test('Blocks execution when target note changes', () {
    approval.createRequest(
      plan: plan,
      contextVersion: 1,
    );

    approval.approve(
      currentPlan: plan,
      currentContextVersion: 1,
    );

    final changedPlan = ActionPlan(
      intent: AgentIntent(
        action: AgentAction.insertTextBelowHeading,
        sourceNote: 'Python notes',
        targetNote: 'Note 5',
        heading: 'Functions',
      ),
      steps: plan.steps,
    );

    final allowed = gate.canExecute(
      approval: approval,
      currentPlan: changedPlan,
      currentContextVersion: 1,
    );

    expect(allowed, false);
  });

  test('Blocks expired approval', () {
    final now = DateTime.now();

    approval.request = ApprovalRequest(
      plan: plan,
      createdAt: now.subtract(const Duration(minutes: 5)),
      expiresAt: now.subtract(const Duration(minutes: 1)),
      contextVersion: 1,
    );

    approval.status = ApprovalStatus.approved;

    final allowed = gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 1,
    );

    expect(allowed, false);
  });
}
