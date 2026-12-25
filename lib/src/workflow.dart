/// Host entry point for the workflow model, with the acting roles every v1
/// workflow can name without declaring them.
library;

import 'core/workflow.dart';

export 'core/workflow.dart' hide TransitionSpec;
export 'modules/default/verdict_role.dart';

abstract final class ActorRole {
  static const author = ActingRole(id: 'author', identity: ActorIdentity.any);
  static const creator = ActingRole(
    id: 'creator',
    identity: ActorIdentity.creatorPair,
    label: 'author',
    placeholder: '<author>',
    mismatchCode: 'actor.creator_required',
  );
  static const reviewer = ActingRole(
    id: 'reviewer',
    identity: ActorIdentity.any,
  );
  static const owner = ActingRole(
    id: 'owner',
    identity: ActorIdentity.rootOwner,
    title: 'Owner',
  );
  static const assignee = ActingRole(
    id: 'assignee',
    identity: ActorIdentity.effectiveAssignee,
    title: 'Assignee',
    mismatchCode: 'actor.different_assignee',
  );
  static const authorOrOwner = ActingRole(
    id: 'authorOrOwner',
    identity: ActorIdentity.creatorOrOwner,
    label: 'author or owner',
    neitherText: 'is neither the author nor the owner',
    mismatchCode: 'actor.author_or_owner_required',
  );
  static const directPerson = ActingRole(
    id: 'directPerson',
    identity: ActorIdentity.directPerson,
    label: 'person',
    placeholder: '<person>',
  );

  static const values = [
    author,
    creator,
    reviewer,
    owner,
    assignee,
    authorOrOwner,
    directPerson,
  ];
}
