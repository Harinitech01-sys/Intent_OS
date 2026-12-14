import 'package:flutter_test/flutter_test.dart';

import 'package:intentos/agent/action_plan.dart';
import 'package:intentos/agent/agent_intent.dart';
import 'package:intentos/agent/approval_controller.dart';
import 'package:intentos/agent/approval_request.dart';
import 'package:intentos/agent/execution_gate.dart';

void main() {
  late ActionPlan plan;
  late ApprovalController approval;
  late ExecutionGate gate;

  setUp(() {
    plan = const ActionPlan(
      intent: AgentIntent(
        action: AgentAction.insertTextBelowHeading,
        sourceNote: 'Source',
        targetNote: 'Target',
        heading: 'Heading',
        content: 'Exact updated content',
        payloadFingerprint: 'fingerprint-a',
      ),
      steps: ['Prepare', 'Approve', 'Apply'],
    );
    approval = ApprovalController();
    gate = ExecutionGate();
  });

  test('valid approval reaches approved state', () {
    approval.createRequest(plan: plan, contextVersion: 7);

    expect(
      approval.approve(currentPlan: plan, currentContextVersion: 7),
      ApprovalStatus.approved,
    );
  });

  test('rejected approval cannot execute', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    approval.reject();

    expect(approval.status, ApprovalStatus.rejected);
    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isFalse,
    );
  });

  test('expired approval cannot execute', () {
    final now = DateTime.now();
    approval.request = ApprovalRequest(
      plan: plan,
      createdAt: now.subtract(const Duration(minutes: 5)),
      expiresAt: now.subtract(const Duration(seconds: 1)),
      contextVersion: 7,
      actionId: 'expired-action',
      actionType: AgentAction.insertTextBelowHeading.name,
      exactTarget: 'Target',
      exactContent: 'Exact updated content',
      payloadFingerprint: 'fingerprint-a',
      contextFingerprint: '7:${AgentAction.insertTextBelowHeading.name}',
    );
    approval.status = ApprovalStatus.approved;

    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isFalse,
    );
    expect(approval.status, ApprovalStatus.expired);
  });

  test('changed parameters invalidate approval', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    const changed = ActionPlan(
      intent: AgentIntent(
        action: AgentAction.insertTextBelowHeading,
        sourceNote: 'Source',
        targetNote: 'Target',
        heading: 'Heading',
        content: 'Different content',
        payloadFingerprint: 'fingerprint-b',
      ),
      steps: ['Prepare', 'Approve', 'Apply'],
    );

    expect(
      approval.approve(currentPlan: changed, currentContextVersion: 7),
      ApprovalStatus.invalid,
    );
  });

  test('changed target invalidates approval', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    const changed = ActionPlan(
      intent: AgentIntent(
        action: AgentAction.insertTextBelowHeading,
        sourceNote: 'Source',
        targetNote: 'Another target',
        heading: 'Heading',
        content: 'Exact updated content',
        payloadFingerprint: 'fingerprint-a',
      ),
      steps: ['Prepare', 'Approve', 'Apply'],
    );

    expect(
      approval.approve(currentPlan: changed, currentContextVersion: 7),
      ApprovalStatus.invalid,
    );
  });

  test('cancelled approval cannot execute', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    expect(approval.cancel(), isTrue);

    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isFalse,
    );
  });

  test('duplicate execution is rejected', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    approval.approve(currentPlan: plan, currentContextVersion: 7);

    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isTrue,
    );
    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isFalse,
    );
  });

  test('replay attack after completion is rejected', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    approval.approve(currentPlan: plan, currentContextVersion: 7);
    gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 7,
    );
    gate.complete(approval: approval);

    expect(approval.status, ApprovalStatus.completed);
    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isFalse,
    );
  });

  test('independent approvals are not blocked by each other', () {
    final first = ApprovalController();
    final second = ApprovalController();
    final secondPlan = const ActionPlan(
      intent: AgentIntent(
        action: AgentAction.saveAsNewNote,
        content: 'Second exact content',
        payloadFingerprint: 'fingerprint-b',
      ),
      steps: ['Prepare', 'Approve', 'Save'],
    );

    first.createRequest(plan: plan, contextVersion: 7);
    second.createRequest(plan: secondPlan, contextVersion: 7);
    first.approve(currentPlan: plan, currentContextVersion: 7);
    second.approve(currentPlan: secondPlan, currentContextVersion: 7);

    expect(
      gate.canExecute(
        approval: first,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isTrue,
    );
    expect(
      gate.canExecute(
        approval: second,
        currentPlan: secondPlan,
        currentContextVersion: 7,
      ),
      isTrue,
    );
  });

  test('concurrent execution attempts allow only one', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    approval.approve(currentPlan: plan, currentContextVersion: 7);

    final attempts = [
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
    ];

    expect(attempts.where((allowed) => allowed).length, 1);
  });

  test('invalid state transitions are rejected', () {
    expect(approval.complete(), isFalse);
    expect(approval.fail(), isFalse);
    expect(approval.beginExecution(), isFalse);

    approval.createRequest(plan: plan, contextVersion: 7);
    approval.reject();
    expect(approval.cancel(), isFalse);
    expect(
      approval.approve(currentPlan: plan, currentContextVersion: 7),
      ApprovalStatus.rejected,
    );
  });

  test('execution failure does not become completed or allow replay', () {
    approval.createRequest(plan: plan, contextVersion: 7);
    approval.approve(currentPlan: plan, currentContextVersion: 7);
    gate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: 7,
    );

    expect(gate.fail(approval: approval), isTrue);
    expect(approval.status, ApprovalStatus.failed);
    expect(
      gate.canExecute(
        approval: approval,
        currentPlan: plan,
        currentContextVersion: 7,
      ),
      isFalse,
    );
  });
}
