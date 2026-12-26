# Workflow YAML reference

[Docs](index.md)

Start with the complete [notice workflow](examples/bulletin.yaml) or [patch](examples/propose.yaml). The [default workflow file](../lib/workflows/default.yaml) shows the review and approval settings together. Paths below use `[]` for a list member. In a patch, select the member by ID instead.

## Files and precedence

1. Without `.dandori/workflow.yaml`, Dandori loads its default workflow.
2. A project file with `type: workflow` replaces that workflow. A project file with `type: patch` modifies it instead. Use a regular file, not a symbolic link.
3. Each [command-line patch](commands.md#host-options) applies to that result in argument order. Dandori validates the combined workflow. A failed layer does not save a partial configuration.

Use a single UTF-8 mapping with `schema: 1`. The limit is 1 MiB per file and 64 levels of nesting. Use spaces, string keys, lists and explicit values. Unknown schema keys, duplicate keys, empty implicit values, anchors, aliases, tags, merges, directives and document markers are rejected. Quoted values are strings. Unquoted `true`, `false`, `null` and canonical decimal integers have their JSON types. `yes`, `012` and `1.0` are strings.

Use unique IDs within each collection. Start with a lowercase ASCII letter, then use lowercase letters or digits, with single hyphens between groups. `id` names an object; `name` may instead identify a handler or a visible heading. References must resolve in the final workflow.

## Patches

A patch has `schema`, `type` and `operations`. Each operation has `op` and `path`. Use dots between keys and selectors like `transitions[id=plan-v3-submit].command`. Do not use numeric indices.

| `op` | Target and `value` |
| --- | --- |
| `set` | Replace an existing scalar with one of the same type. `id`, `type` and `schema` are immutable. The text below the table lists module settings where it can do more. |
| `append` | Add a mapping with a new `id` to a supported ID list. The list can be omitted in the base. |
| `remove` | Select one existing list member by ID. Omit `value`. |

A patch cannot change `roles` or `modules`. Declare them in the complete workflow.

A patch can append to the ID lists that schema 1 defines and to module fields declared with [`patchableIdList`](#patchable-id-lists), such as `reviewers`, each reviewer's `attachments`, `raiseRules` and a step's `choices`. Inside a `workflowFields` value or a `params` mapping, `append` works only if the list has the name of a schema 1 ID list, such as `checks`.

For the single values that the shipped modules own, `set` can also add an omitted value or replace a scalar of the wrong type, including `null`. These are the step settings `selection`, `release`, `cycle` and `roundLimit`, a cycle's `rounds` and `legacyRounds`, `verdictRole`, `acceptanceMinimum`, `minWork`, `maxWork`, `generatedChildKind`, `generatedChildFormat` and the keys of `testLock`. The new value must have the type that the setting requires. `set` cannot replace a list or map, and it cannot create the step, cycle or other mapping that holds the value.

Later operations see earlier edits. The last valid scalar change wins. Check for broken references after removing a member. A schema default is not an explicit scalar in the source file.

## Workflow defaults

A complete workflow declares its `id`, `kinds`, `steps` and `transitions` alongside `schema` and `type`. See [schema 1 defaults](../lib/workflows/schema-v1.yaml) for the exact ordered metadata and lock lists. Omit these settings unless you need different storage or history rules.

| Keys | Meaning and defaults |
| --- | --- |
| `formatVersion`, `summaryMaxScalarLength`, `summaryFieldName` | Positive format number (1), positive summary limit (240) and metadata name (`summary`). |
| `fieldOrder` | Ordered metadata keys, from `format` through `locks`. |
| `createAction`, `editAction`, `editSectionField`, `importAction` | Creation (`create`), edit history (`edit`), edit target (`section`) and import (`import`). The CLI still uses `replace` for edits. |
| `cliChannel`, `bootstrapChannel`, `terminalApprovalProvider` | Channel names `cli`, `bootstrap` and terminal provider `terminal`. |
| `lockExtraFields`, `titleLockKey`, `identityLockKey`, `identityLockFields` | Extra lock entries (`title`, `summary`, `identity`), title and identity key names, and identity inputs (`format`, `id`, `kind`, `owner`). |

## Kinds and layouts

`kinds[]` declares `id`, single lowercase letter `prefix`, boolean `root`, allowed `children` (kind IDs), positive `createFormat` and nonempty `formats`. A child kind needs a safe `directory` name. Choose one root kind. Keep old layouts available if records still use them.

Each `kinds[].formats[]` has a unique `id`, positive `format` number within the kind, `initial` step ID and ordered `sections`. The kind's `createFormat` selects the number for new records. A step's `formatRef` uses the ID, not that number.

| Format key | Value |
| --- | --- |
| `bootstrapInitials`, `canHaveChildrenIn` | Lists of starting steps for existing history and steps permitting children. Defaults: the initial step alone and no child-bearing steps. |
| `hasOwner` | Boolean, true by default for a root, false otherwise. |
| `allowsAssignee`, `allowsDepends`, `allowsDependencyTarget`, `allowsDesignRefs` | Boolean permissions, all false unless enabled. Both ends of a dependency need the appropriate permission. |
| `fields[]` | `id`, `type` (`string`, `integer`, `boolean`), optional `required` flag and optional `ratingScale` for strings. Do not reuse core metadata names. Supply values with [create](commands.md#create). |
| `sections[]` | `id`, visible `name` and `shape`: `prose`, `bulletList`, `openQuestions`, `designBlocks`, `labeledFields`, `triageChecklist` or `designDetail`. Use `requiredLabels` for ordered labels. Optional `role`: `criteria` or `riskBar`. |
| `descriptionSection`, `lockedSections` | Description section ID and list of section IDs covered by locks. |
| `editRules[]` | `id`, allowed `steps`, `actor` and `sections`. Flags `allowAnySection`, `allowDesignBlock`, `allowSummary` permit broader edits. |
| `import` | Allowed `steps`, `actor` and `requiredFields` for recovering body edits. |
| `readSteps[]` | `id`, read handler `step` and permitted `steps`. Top-level `readCommands[]` maps `id`, `command`, `step`, optional `options` and `actorRole` to that handler. `actorRole` must name a role listed in top-level `roles`. Omitting `actorRole` on a custom module read fails at load with `modules.missing_actor_role`; the shipped packet reads default to `reviewer`. |
| `designProfile`, `ratingField` | Profile ID and custom rating field ID. See [review policy](#review-policy). |

### Test locks

The shipped `default` module owns the `testLock` map on a format. It lets an item seal its test files before the code exists. Without that module the key is unknown, unless another selected module declares it with its own rules.

```yaml
formats:
  - id: chapter-v1
    testLock: {directory: test, marker: PENDING}
```

| `testLock` key | Value |
| --- | --- |
| `directory` | Required. Relative test directory with forward slashes and no trailing slash. |
| `marker` | Required. Single line of text that marks a pending test. |
| `maxFiles`, `maxFileBytes`, `maxTotalBytes` | Positive limits. Defaults: 128 files, 2097152 bytes per file and 16777216 bytes in total. The total must be at least `maxFileBytes`. |
| `excludeLockedFromSize` | Boolean, false by default. When true, code review leaves verified locked files out of the changed-line count. |

The changed-line count also feeds the `changedLines` raise rules. In the default workflow a change of 100 lines raises the review to medium and one of 400 lines raises it to high. With `excludeLockedFromSize: true`, an item with long locked tests can therefore get a lower level and fewer reviewers. The default workflow sets it on `change-v1` and leaves it off on `story-v3`.

A format with `testLock` needs exactly one transition with the `testLockManifest` guard. A transition with `testLockManifest`, `testLockGrant` or `testLockUpgrade` needs `testLock` on its own format version, and `testLockGrant` also needs `approvalPurpose`. The guards `ancestorTestLocked` and `testLocked` need no setting on their own format.

While any format version has a `testLockManifest` guard, Dandori also checks every sealed lock each time it validates the records, whatever status the locked item is in:

- A locked file that names a task needs that task to be a direct child of the locked item. Otherwise the error is `test_lock.invalid_task`.
- Code review can accept that a locked file is gone. The file must be a test suite in the directory that the lock recorded, every lock that lists it must have introduced it, and all their tasks must be dropped. Otherwise the error is `test_lock.invalid_retirement`.

When no task is ready, [next](commands.md#next) lists waiting parents. An item with `testLock` and no sealed lock appears there with its lock command if its status is one the lock transition starts from, or if it is blocked. It appears with no children and with open children too. An item whose kind has no `children` never appears, and a root appears only in a status listed in `canHaveChildrenIn`. The list only suggests the command. The guards still decide whether it runs.

Without the `default` module the names `testLockManifest`, `testLockGrant` and `testLockUpgrade` carry no pairing rules, record checks or place in the waiting list, and a custom module can use them for its own checks. To use real test locks, select `default` and its guards.

A patch can `set` each of the six keys, including one that the map omits or that holds a single value of the wrong type. It cannot replace a list or map under a key. It also cannot create, replace or remove the `testLock` map itself. Dandori checks each operation, so remove a bad one even if a later operation removes the format.

| Error | Cause |
| --- | --- |
| `modules.missing_field`, `modules.unknown_field`, `modules.type` | A required key is missing, a key is unknown, or a value has the wrong type. |
| `modules.immutable` | A patch tries to replace or remove the map, append to it or remove one of its keys. |
| `test_lock.invalid_policy` | A value has the right type but is not allowed, such as a blank marker or a limit below 1. |
| `test_lock.invalid_binding` | The setting and its guards do not match. The error names the format or the transition. |

A module callback that may read `default` settings gets the decoded map at the format path, or `null` when the format has none.

Dandori reports these errors before it reads skill files or starts a provider. In a workflow with several faults, fix the reported one and load again.

A Dart host that builds its own `Workflow` must supply the decoded map, with all six keys, in `scopedExtensions` under `default`, `testLock` and the path `kinds[id=<kind>].formats[id=<format>]`. Set `KindSpec.name` and `KindSpec.formatId` to the same two IDs, and put the `testLockManifest` guard on one transition of that format. If the IDs differ, the guard has no setting and validation fails with `test_lock.invalid_binding`.

### Proposal acceptance

The shipped `default` module owns the optional `acceptanceMinimum` value on a format. It names the level from `levels` at which a proposal needs the owner's acceptance. A proposal below that level can be released by its review alone.

```yaml
formats:
  - id: change-v1
    acceptanceMinimum: medium
```

Each format version has its own value. A record uses the value of the version it was created with, even after `createFormat` names a newer version. The first submission seals the level, its rank and the workflow sources in the record. Later submissions keep that seal. If the workflow then sets a level with a higher rank, submission stops with `proposal.policy_drift`. A lower one has no effect on the sealed record.

The owner's `accept` counts as approval only if its transition has the `proposalAcceptancePolicy` guard. `grantsChildren: true` alone lets the record create child records and approves nothing.

This matters for every action with an edge whose gate has the `needsCodeAcceptance` check, whatever the action's name. The check passes when the risk is at or above the sealed level and the owner has approved neither the proposal, through a guarded `accept`, nor the code. In earlier versions any step that granted children made it fail. In a workflow without the guard:

- The gated edge is now taken. In the shipped layout, `submit-code` moves the record to `awaiting-code-acceptance` until the owner accepts the code. Earlier versions skipped that step and refused the submission with `code_review.acceptance_required`.
- Any other action, such as `block`, now succeeds through its gated edge. Earlier versions used a later edge, or refused the action with `workflow.gate_unmet` if there was none.
- An edge behind the negated check `"!needsCodeAcceptance"` is no longer taken. The action uses the next edge from the same step that applies. If a `restoreBeforeBlock` edge comes before that edge, Dandori refuses the action with `states.transition`, so list the restore edge last.

`submit-code` also works in two layouts where earlier versions refused it with `code_review.acceptance_required`. In one, an edge behind the negated check comes before the edge to the waiting step. In the other, the record's own step has edges with the check, but the first edge with it starts from a different step. In both, a submission at or above the sealed level now moves to the waiting step. This includes a proposal that review alone released and whose code later reaches the sealed level. Records that earlier versions accepted stay valid.

If only other steps have edges with the check, `submit-code` at or above the sealed level is still refused with `code_review.acceptance_required`, unless it moves to the same step as the first of those edges. Put the check on the edges of the record's own step too. Give the edge to the waiting step a gate with `needsCodeAcceptance`, and list the edge to review after it.

To make the first `accept` count as approval, bind the guard to it:

```yaml
guards:
  - {id: proposal-acceptance-policy, name: proposalAcceptancePolicy}
```

Without the `default` module the key is unknown, unless another selected module declares it with its own rules. If a workflow without `default` sets it, remove the setting, select `default`, or declare the field in your own module.

A patch can `set` the value on an existing format, also when the format omits it or holds a single value of the wrong type. It cannot create the format, replace a list or map, append to the value or remove it. Dandori checks the type in every operation, so remove a bad one even if a later operation repairs the value or removes the format.

| Error | Cause |
| --- | --- |
| `modules.type` | The value is not a string. This includes `null`. |
| `modules.immutable` | A patch tries to append to the value or remove it. |
| `modules.unknown_field` | No selected module declares the key. |
| `proposal.invalid_minimum` | The value is blank or is not a level ID in `levels`. In a Dart host it can also be `null` or another value that is not a string. |
| `proposal.acceptance_minimum_missing` | A transition with the `proposalPolicy` guard ran on a format without the value. The workflow still loads. |

Dandori checks every format version when it loads the workflow, even if no transition uses the value, and before it reads skill files or starts a provider. The errors name the format path. Set the value to a declared level ID, exactly as written there.

A module callback that may read `default` settings gets the level ID at the format path, or `null` when the format has none. Do not use `null` to detect whether `default` is selected.

A Dart host that builds its own `Workflow` must supply the level ID in `scopedExtensions` under `default`, `acceptanceMinimum` and the path `kinds[id=<kind>].formats[id=<format>]`. Set `KindSpec.name` and `KindSpec.formatId` to the same two IDs on every format version. If the IDs differ, Dandori still checks the value but no format uses it. To set no threshold, leave the path out. Do not supply `null`.

### Rated work limits

The shipped `default` module owns the optional `minWork` and `maxWork` values on a format. They limit how many bullets its `ratedBulletList` section may hold.

```yaml
formats:
  - id: change-v1
    minWork: 1
    maxWork: 3
```

Each value is an integer of at least 1, and `minWork` cannot exceed `maxWork`. Without `minWork` the section needs one bullet. Without `maxWork` it has no upper limit. A limit does not need a format that generates records.

Each format version has its own limits. They apply when a record is created, edited, imported, read or checked, and when Dandori works out its risk. A tighter limit therefore also makes stored records with too many or too few bullets fail. Saved review rounds are not counted again.

A patch can `set` either value on an existing format, also when the format omits it or holds a single value of the wrong type, including `null`. The last valid value wins. A patch cannot create the format, replace a list or map, append to the value or remove it.

| Error | Cause |
| --- | --- |
| `modules.type` | The value is not an integer. This includes `null`. |
| `modules.immutable` | A patch tries to append to the value or remove it. |
| `modules.unknown_field` | No selected module declares the key. |
| `modules.duplicate_owner` | Two selected modules declare the key, or two shipped or internal modules supply format limits. |
| `modules.invalid_value` | The value is below 1, the limits are reversed, or the format has no `ratedBulletList` section. In a Dart host the value can also be `null` or another type, or its path can name no format version or more than one. |

Dandori checks every format version when it loads the workflow, before it reads skill files or starts a provider. The errors name the format path and the key.

Two kinds of workflow that loaded in earlier versions now stop:

- A workflow sets `minWork` or `maxWork` but does not select `default`, for example with `modules: []`. It fails with `modules.unknown_field` at the key. Select `default` to keep the limit. If you do not need the limit, remove the key and every patch that targets it, but then a record can hold any number of bullets. Workflows that omit `modules` still select `default`. Another selected module can declare the key with its own rules, and then the shipped limits do not apply.
- A patch sets a value of the wrong type and a later operation corrects the value or removes the format. Dandori checks the type in every operation, so it fails with `modules.type` at the bad one. Delete that operation or give it a valid value.

A `set` that failed before because the format omitted the limit or held a wrong type now takes effect. It can make stored records fail, so review your patches before you upgrade.

A module callback that may read `default` settings gets the integer at the format path, or `null` when the format has none. It got `null` before.

A Dart host that builds its own `Workflow` must supply each limit in `scopedExtensions` under `default`, the key and the path `kinds[id=<kind>].formats[id=<format>]`. Set `KindSpec.name` and `KindSpec.formatId` to the same two IDs, and give each format version of a kind its own ID. The kind itself counts as a version when a record can resolve to it, so then it needs its own ID to have settings, and it cannot share the ID of a version that has some. A limit on an ID that two versions share fails with `modules.invalid_value`. A version with a missing or blank ID has no settings. To set no limit, leave the path out. Do not supply `null`.

Give the codec and the runner of a Dart host the same registry, and include `default` in it. `MarkdownCodec` uses the shipped registry when it has no other. The codec applies its own limits when it reads or writes a record, and the runner applies the limits of its registry. If they differ, the stricter limit wins and Dandori refuses the command before it writes the refused change. A host that copies a registered internal module must copy `internalFormatPolicy` as well as its fragments and validators.

### Generated records

The `default` module also owns `generatedChildKind` and `generatedChildFormat`. Together they make a format create one child record for each bullet in its `ratedBulletList` section.

```yaml
formats:
  - id: change-v1
    generatedChildKind: task
    generatedChildFormat: 3
```

Set both values or neither. `generatedChildKind` names one of the kind's `children`. `generatedChildFormat` is the number of a declared format of that kind. It does not have to be the kind's `createFormat`.

Dandori creates the children when a transition moves the record into a status in `canHaveChildrenIn` from a status outside it. It lists them in a receipt under `release` in the same history event. `check` requires the receipt on those events and refuses it on every other event, unless `release` is required or optional evidence there. A move from one status in the list to another creates nothing. Nobody can create a child of such a record by hand.

A check or trigger cannot supply `release` when the transition needs a receipt. Dandori then refuses the transition with `workflow.conflicting_output` and writes nothing. Earlier versions replaced the value. Remove `release` from the output. You can still list it as optional evidence.

A trigger can return a `release` value that its transition does not list. On a format that generates records, the transition then fails with `evidence.fields` when it needs no receipt. On any other format Dandori ignores the value, as it ignores any other evidence from a trigger that the transition does not list. Earlier versions refused it there too.

Dandori must be able to fill every section of the generated format. A section needs the shape `triageChecklist` or `designDetail`, the `descriptionSection` name, the `criteria` role with a `criteria` section on the source format, or a `defaultText`. Dandori does not check the rest of the mapping when it loads the workflow, for example that the source has a design profile.

The transition fails with `record.format` and writes nothing in these cases:

- The mapping is incomplete. The source format needs `designProfile` and a `designBlocks` section. It also needs a section with the `criteria` role if the generated format has one, even when that one has a `defaultText`. The generated format needs `ratingField`, `descriptionSection`, a `triageChecklist` section and a `designDetail` section. The error gives the name of the absent part under `missing`. Add it to the format.
- A bullet is longer than `summaryMaxScalarLength`. The reason gives the number of the bullet. Shorten the bullet.
- The format generates no records. A `triageChecklist` section on the source format causes this, because Dandori then reads the ratings from the checklist and not from the bullets. Earlier versions made the transition and created nothing. Remove the checklist from the source format.
- Dandori cannot write one of the generated records. The reason gives its number. If a section validator of a module refuses the record, the error has the rule and field of the validator instead.

The error names the source record and its `ratedBulletList` section. In every case but the third, earlier versions failed with `cli.internal_error`.

Dandori writes the source record first and then each generated record. If it stops in between, the next command that writes creates the missing records from the source record and the receipt. Before the first write, and in a preview, Dandori therefore checks that it could repair the change. If not, the transition fails with `record.format` at `release`. This happens when a trigger or check edits a section that the generated records copy, in the same transition. Edit the section in an earlier transition. Earlier versions made such a transition and could not repair it. A module or codec that returns different output each time also causes it.

The receipt also records who created the source record. Repair does not use that name, so it does not notice a wrong one.

The errors at load are those in [Rated work limits](#rated-work-limits). `modules.invalid_value` also covers a missing half of the pair, a kind that is not an allowed child, a format number that the kind does not declare, a source format without a `ratedBulletList` section and a section that Dandori cannot fill.

The two kinds of workflow that now stop loading also stop for these settings. Before you remove the pair instead of selecting `default`, run `check` and make sure that it lists no pending children. Then look for stored records with a `release` receipt, and read [Receipts without the pair](#receipts-without-the-pair).

A patch can add both values to a format that omits them. Records that already passed through such a transition then have no receipt, so `check` fails on them.

A Dart host supplies both values as described for the limits.

#### Receipts without the pair

Only a format version with the pair has receipts. On any other version, a `release` value is ordinary evidence.

- If the event does not allow `release` as evidence, `check` refuses the stored value.
- If `release` is required or optional evidence there, Dandori keeps the value and does not act on it. `check` can then succeed although children are missing. Dandori reports no pending children, creates none and does not protect their IDs. The value does not block a write, an import or `migrate-store`. The check `parentChildrenComplete` looks only at the children that exist. An approval of code does not list the children of the value as `generatedChildren`.

Earlier versions treated every listed `release` value with a list of children as a receipt. If a value of yours records children that Dandori generated, restore the pair and the workflow files that generated them before you continue. If it is unrelated, leave it as it is. You do not have to change stored records. An approval that lists `generatedChildren` from an earlier version stays valid.

#### Pending children in the output

`check`, `list` and `show` report children that a receipt lists but the store does not have, under `releasePending`. The name belongs to `default` only where a format generates records:

- If any format in the workflow has the pair, no other module can declare the top-level field `releasePending` for `show`. Loading fails with `modules.reserved_slot`, without a file or line. A patch that adds the pair has the same effect. Rename the field or declare it under `namespaced`.
- Without the pair, another module can declare it for `show`. It can always declare it for `next`.
- `after` cannot name `releasePending`. That fails with `modules.unknown_anchor`.

`prime` leaves a parent with missing children out of its global errors, so that the briefing still covers other work. It does this only for the error that `default` itself returns from `parentChildrenComplete`. If a module or store reports `graph.missing_released_child`, `release.digest_mismatch` or `release.pending` on its own, `prime` now stops with exit code 1. Correct the problem that the error describes.

If the code that reads a receipt throws, the command fails with `record.format` at the parent and writes nothing more. If the command had already finished its writes, it succeeds and prints the error as a warning.

## Steps and transitions

`steps[]` maps `id` and `formatRef` to a stored `status`. Use `terminal: true` for a final step. Optional `role` tells the engine how to interpret `active`, `blocked`, `done` or `dropped`. A `skill` names an instruction set. Review steps can set `selection`, `choices` and `release` from the `default` module, and `cycle` and `roundLimit` from the `cycles` module. See [Review policy](#review-policy).

`transitions[]` declares `id`, CLI `command`, `actor` and ordered `edges`. `actor` names a [role](#roles). Use a guard such as `distinctReviewer` when a reviewer must be independent.

- `edges[]`: give each edge an `id`, `from` step and `to` step, or use `restoreBeforeBlock: true` instead of `to`. The first eligible edge wins. List a `restoreBeforeBlock` edge after all `to` edges of the same step. Dandori refuses a move along a `to` edge listed after it with `states.transition`. An edge without gates must come last, so each `to` edge before the restore edge needs a gate. `gates` lists gate IDs. `loop` names a counter in `loops[]` with `id` and positive integer `limit`. Every cycle needs a bound.
- `gates[].checks[]`: each gate has an `id` and ordered checks. Each check has `id`, handler `name` and optional scalar `params` mapping. All must pass. Quote a negated name such as `"!desk.closed"`. False can select a later edge; a handler error stops the operation. Transition `guards[]` use the same binding fields and can refuse the write.
- `requiredFields` and `bootstrapExtraFields` list evidence IDs. `lockEffect` is `none`, `computeAndSet`, `clear` or `retain`. `verdictRole` is `pass` or `request`. `writesSections` lists writable section IDs; `adviceSection` selects the destination for advice.
- `setsBlocked`, `recordsAuthorship` and `grantsChildren` mark special effects. `suggest: false` hides an action from suggestions. `successNote` supplies a message. `approvals[]` pairs a channel `id` with its `provider`.
- `evidenceFields[]` defines `id` and `kind`. Choose `nonblankText`, `structuredJson`, `constantString` (with `constantValue`), `passPosition`, `locksMap`, `orderedSectionList` or `editSectionTarget`. `cliOption` gives the option name without dashes; `placeholder` labels its value in help.

The YAML loader checks the final edge order after applying patches. If you build edges directly in Dart, put the ungated fallback last for each source yourself. At the round limit, a fallback before the code review release gate can send a request or revision to the wrong status. `check` can then reject the history the CLI wrote.

## Roles

A role decides who may run a transition, edit a record or import body edits. These role IDs work without a declaration:

| Role ID | Identity |
| --- | --- |
| `author`, `reviewer` | `any` |
| `creator` | `creator-pair` |
| `directPerson` | `direct-person` |
| `owner` | `root-owner` |
| `assignee` | `effective-assignee` |
| `authorOrOwner` | `creator-or-owner` |

To use your own names, list them in top-level `roles`. Give each role that writes an `id` and an `identity`. Then use the ID as an `actor`:

```yaml
roles:
  - {id: editor, identity: creator-pair}
  - {id: publisher, identity: root-owner}
  - auditor
```

| Identity | Who may write |
| --- | --- |
| `any` | Any person, with or without an agent. |
| `creator-pair` | The person and agent that created the record. Both must match. |
| `direct-person` | Any person, without an agent. |
| `root-owner` | The owner of the root record, without an agent. An owner stored on a child does not count. |
| `effective-assignee` | The record's assignee. If it has none, its own owner, then the root owner. An agent may act for them. |
| `creator-or-owner` | The person and agent that created the record, or the root owner without an agent. |

A root kind with `hasOwner: false` has no owner. Under such a root, `any`, `direct-person` and `creator-pair` work as usual, and `creator-or-owner` accepts only the creator. Dandori refuses `root-owner` actions, every step with approvals, and `effective-assignee` actions on a record that has no assignee and no owner of its own. The refusal code is `states.actor`. `show`, `next` and `prime` do not suggest a step that nobody can run.

A plain ID such as `auditor` can only label a read command through `actorRole`. Using it as an `actor` fails at load. You can list one of the built-in IDs as a plain ID for the same purpose, but you cannot give it another identity. Each ID may appear once.

Changing a role's identity in a workflow that has records also changes how `check` reads their history. An old action then fails if its actor does not satisfy the new identity.

## Review policy

**Migrating a custom workflow to named cycles.** If your workflow defines review steps, add a top-level `reviewCycles` map when you upgrade to the named-cycle release. For example:

```yaml
reviewCycles:
  editorial: {rounds: 5, legacyRounds: 3}
```

Add `cycle: editorial` to each review step that shares this budget, including steps in older formats. Choose your own cycle names. Each step needs a binding even if it has a `roundLimit` override. The override takes precedence over `rounds` for new submissions. Set `legacyRounds` to the budget for old records without a pin. Existing pins stay in effect. Use positive integers. Workflows without review steps need no change.

| Setting | Meaning |
| --- | --- |
| `levels[]` | IDs with strictly increasing positive integer `rank`. |
| `triageTriggers[]` | Ordered question IDs with a `minimum` level ID. |
| `designProfiles[]` | `id`, `triageBlock`, distinct `lightTier` and `fullTier`, answer lists `hitAnswers` and `clearAnswers`, and ordered `lightBlocks` and `fullBlocks`. Full includes all light blocks. |
| `ratingScales[]` | `id` and `values[]`, each with an `id` and `level`. |
| `reviewers[]` | `id`, `skill` and `attachments[]`. An attachment has `id`, review `step` and `when` (`always` or `minimum` with `rank`). |
| `steps[].selection` | `default` uses the required roles. `explicit` adds configured `choices[]` by ID. `auto` allows justified additions at submission. Neither removes required roles. `roundLimit` bounds a batch; `release` names the step reached when further fixes need owner action. |
| `raiseRules[]` | Each has `id`, `kind` and `level`. Match `changedLines` with `threshold`, `pathSegment` with `segments`, `exactPath` with `paths`, `addedText` with `literal`, or `pluginBinding`. A `trigger` names the associated triage question. |

The shipped `default` module owns `reviewers`, `raiseRules`, the step settings `selection`, `choices` and `release`, and the transition setting `verdictRole`. A workflow that does not select `default` cannot use them. Dandori then refuses the key with `modules.unknown_field`, even if its value is an empty list. Remove the key, select `default`, or select another module that declares the key.

| Step setting | Accepted value | Errors |
| --- | --- | --- |
| `selection` | `default`, `explicit` or `auto`. An omitted setting works as `default`. | `review.invalid_selection` |
| `choices` | A list of `{id: REVIEWER}` entries. Each reviewer must exist and be attached to the step, in every selection mode. The list can be empty. | `review.invalid_choice`, `review.duplicate_choice`, `review.unknown_choice`, `review.unattached_choice` |
| `release` | The ID of a step with the same `formatRef`. | `review.invalid_release` |

A value of another type, including `null`, fails with `modules.type`. A choice without `id` fails with `modules.missing_field`, and another key in it fails with `modules.unknown_field`. Each error gives the file and line of the bad value. For an unknown choice or release step, the line where the step is defined follows.

A patch can `set` the `selection` or `release` of an existing step, also when the step omits it or holds a single value of the wrong type, including `null`. For example, it can change `selection: null` to `auto` or `release: false` to a valid step ID. It cannot replace a list or map. `append` and `remove` on these two settings fail with `modules.immutable`.

The new value must be a string. Any other type fails at that operation, even if a later operation corrects it or removes the step. Dandori checks the string after all patches, so a later operation can still correct an unknown selection or step ID.

Adding or repairing one of these settings can switch on review for the step. The step then has a review policy, so it needs the `cycles` module, a `cycle`, a `release` step and a reviewer with `when: always`. See [Modules](#modules). With `auto`, a submission can add reviewers. With `explicit`, each submission also gets the reviewers in the step's `choices`. To keep a setting omitted, do not `set` it.

Each raise rule needs a unique workflow ID, a `kind` and a declared `level`. A `trigger` must name an entry of `triageTriggers`. Dandori checks every rule, including rules that no submission uses.

| Kind | Required operand |
| --- | --- |
| `changedLines` | `threshold`, a positive integer |
| `pathSegment` | `segments`, a list of unique, nonblank strings with at least one entry |
| `exactPath` | `paths`, a list of unique, nonblank strings with at least one entry |
| `addedText` | `literal`, a nonblank string |
| `pluginBinding` | None |

A rule with an operand of another kind fails, even if that operand is empty. A wrong value fails with `review.invalid_raise_rule` and a repeated ID with `review.duplicate_raise_rule`. Wrong types, missing keys and unknown keys use the same `modules` codes as the step settings. For an unknown level or trigger, the line where the rule is defined follows the line of the bad value.

## Modules

Workflow modules are trusted Dart code compiled into the host application. They run in process with the host's permissions. Stock CLI users cannot install or load module code through YAML. External plugins under `providers[]` still run out of process.

Pass `WorkflowModule` instances to `loadWorkflow(..., modules: [...])` in the Dart host to install modules. The shipped catalog installs `cycles` and `default`.

- **Explicit selection.** New workflows declare a top-level `modules` list of installed IDs, such as `modules: [desk]`. Dandori loads only the listed modules and breaks ties for anchored fields and prime rules in selection order.
- **Dependencies.** A module that always needs another module lists its ID in `WorkflowModule.depends`. If only one check, read step or field needs it, list the ID in the `depends` of that `ModuleCheck`, `ModuleReadStep` or `ModuleFragment` instead.
  - Dandori checks `WorkflowModule.depends` for every selected module, before it applies patches.
  - It checks the other lists on the patched workflow, before it starts any provider, and only for what the workflow uses. A check is used when a guard or a gate names it. A read step is used when `readCommands` or a format's `readSteps` names it. A field is used when the workflow sets it, even to `null`. A patch can therefore add or remove a requirement.
  - A required module that is not in `modules` fails with `modules.missing_dependency`. Dandori never adds or reorders modules itself, and two modules may require each other.
  - An invalid ID or the module's own ID in a list fails with `modules.invalid_id`. A repeated ID fails with `modules.duplicate`. Dandori checks this in every list of a selected module, used or not.
  - The shipped `default` module needs `cycles` only for the checks `reviewVerdict`, `codeReviewSubmit`, `codeReviewVerdict` and `codeReviewRelease`, and for a step with a review policy. A step has one when it sets `selection`, `release` or a nonempty `choices` list, or when a reviewer is attached to it. Without those, `modules: [default]` works alone. If a workflow already has code reviews and still uses `codeReviewSubmit`, keep `cycles` selected.
- **What a callback can read.** `extension(moduleId, key)` returns settings of the callback's own module and of the modules it declares. Every callback can read the modules in `WorkflowModule.depends`. A check, read step or field validator can also read the modules in its own `depends`.
  - Any other module is refused, even if it is selected or if a declared module depends on it. The message names the setting, its path and the list to extend. A field validator fails the load with `modules.missing_dependency`. Other callbacks fail with their run-time rule, such as `modules.check_failed`.
  - `show`, `next` and `prime` report a check that fails this way as the reason the command is blocked, even if the check also reads the actor. They cannot decide a handler, or a check that needs the actor. If such an undecided check comes first in the gates of the same edge and a later edge is still open, the command stays suggested. `show` and `next` then add the failure to `warnings`. When `next` has no item to suggest, it reports the failure only if its normal run reaches it. `prime --json` adds its code to `diagnosticCodes`, and its reason if the item has no other code. Plain `prime` prints only the command, and an item for which `prime` suggests a read step does not show the failure. Checks after a suggested edge do not run, so their failures are not reported.
  - A parent hint after a write follows the same rules. If the hint itself fails this way, the write stands and the result carries a warning.
  - The validator of a field runs once if the workflow sets that field, even if the decoded value is `null`.
  - A setting that a declared module does not have at that path is `null`. The callback decides whether that is an error.
- **Omitted `modules` versus `modules: []`.** Omitting `modules` in a `schema: 1` workflow keeps the legacy selection `[cycles, default]` so existing v1 workflows load unchanged. Writing `modules: []` selects no modules; the engine runs with core checks only and loads no shipped review rules, read steps or display fields.
- **Diagnostics.**
  - *Load-time YAML and selection rules* report the source file, line number and offending field, ID or command (plus the module ID when a module owns the field or dependency): `modules.unknown`, `modules.invalid_id`, `modules.duplicate`, `modules.missing_dependency`, `modules.type`, `modules.unknown_field`, `modules.missing_field`, `modules.invalid_value`, `modules.immutable`, `modules.unknown_shape`, `modules.unknown_read_step`, `modules.unknown_check`, `modules.invalid_gate_check`, `modules.unknown_role` and `modules.missing_actor_role`.
  - *Load-time registry rules* report the module ID and conflicting registration name, slot, anchor or rule ID (without a YAML file or line): `modules.invalid_fragment`, `modules.duplicate_owner`, `modules.invalid_check`, `modules.reserved_slot`, `modules.duplicate_slot`, `modules.unknown_anchor`, `modules.invalid_rule`, `modules.duplicate_rule` and `modules.shadow`.
  - *Run-time rules* report a failing module callback or invalid output during validation, reads, checks or projections: `modules.section_validator_failed`, `modules.check_failed`, `modules.read_failed`, `modules.invalid_read_data`, `modules.projection_failed`, `modules.undeclared_slot` and `modules.invalid_projection`.

Minimal public registration (imports only `package:dandori/dandori.dart`):

```dart
import 'package:dandori/dandori.dart';

final deskModule = WorkflowModule(
  id: 'desk',
  workflowFields: {'desk': (node) => node.value as String},
  sectionValidators: {
    'deskCode': (ctx) => ctx.body.trim().isEmpty
        ? Diagnostic(
            location: ctx.location,
            field: ctx.sectionName,
            rule: 'desk.empty',
            reason: 'Desk section must not be empty.',
            repair: 'Add a desk code.',
          )
        : null,
  },
  readSteps: {
    'deskRead': ModuleReadStep(
      run: (ctx) => (
        data: {'desk': ctx.graph.workflow.extension('desk', 'desk')},
        plain: null,
        diagnostics: const [],
      ),
    ),
  },
  descriptions: [
    ModuleDescription(
      target: ModuleTarget.show,
      namespaced: ['desk'],
      describe: (ctx) => (
        topLevel: const {},
        namespaced: {'desk': ctx.workflow.extension('desk', 'desk')},
      ),
    ),
  ],
);
```

Complete minimal YAML workflow for `deskModule`:

```yaml
schema: 1
type: workflow
id: newsroom
modules: [desk]
desk: CITY
roles: [editor]
readCommands:
  - {id: inspect, command: inspect, step: deskRead, actorRole: editor}
kinds:
  - id: note
    prefix: n
    root: true
    children: []
    createFormat: 1
    formats:
      - id: note-v1
        format: 1
        initial: open
        readSteps:
          - {id: inspect-open, step: deskRead, steps: [open]}
        sections:
          - {id: desk, name: Desk, shape: deskCode}
steps:
  - {id: open, formatRef: note-v1, status: open}
  - {id: closed, formatRef: note-v1, status: closed, role: done, terminal: true}
transitions:
  - id: close
    command: close
    actor: owner
    edges: [{id: finish, from: open, to: closed}]
```

### Patchable ID lists

A patch can edit a `ModuleFragment` field only where the fragment allows it. A `ModuleField` with `patchable: true` lets a patch `set` one value. If the field holds a list of mappings with IDs, set `patchableIdList: true` on the fragment:

```dart
WorkflowModule(
  id: 'press',
  fragments: [
    ModuleFragment(
      scope: ModuleScope.step,
      key: 'roster',
      patchableIdList: true,
      decode: (node) => node.value,
    ),
  ],
)
```

A patch can then add the list to a step that omits it:

```yaml
schema: 1
type: patch
operations:
  - {op: append, path: "steps[id=open].roster", value: {id: ada, desk: city}}
  - {op: set, path: "steps[id=open].roster[id=ada].desk", value: sport}
```

- `set`, `append` and `remove` follow the general rules in [Patches](#patches) everywhere inside the field, including nested lists of any name.
- The patcher does not check names or values inside the field. `decode` receives the field after all patches and must reject what it does not accept. A list appended under a wrong name therefore fails in `decode`, unless a later operation removes the member that contains it.
- `patchableIdList` works at every scope. Combining it with `scalar`, `fields` or `entryFields` fails with `modules.invalid_fragment`.
- To report a bad entry, return a `Diagnostic` whose `field` is the full path with list positions, such as `steps[id=open].roster[1].desk`. Dandori then reports the file and line of that value, even if a patch supplied it.

Changes for existing modules and hosts:

- A patch can no longer append to `reviewers`, `attachments`, `choices` or `raiseRules` inside a `workflowFields` value or another module's parameters. Before, the name alone was enough. The append fails even if a later operation removes the list. Keep the list in the complete workflow, replace the member that contains it, or declare the field as a fragment with `patchableIdList`. `set` and `remove` still work inside `workflowFields` values.
- The shipped `default` module now declares `reviewers`, `raiseRules`, `selection`, `choices` and `release` as fragments. A module that copies its registration must copy `fragments` as well as `workflowFields`. Use `append` to add a reviewer. `set` on the whole `reviewers` field no longer works when the field is omitted or has another type.
- The internal functions `composeEffectiveWorkflow`, when called without `modules`, and `applyPatchLayers`, when called without a fragment index, do not know which module fields are patchable. Pass `modules: []` to `composeEffectiveWorkflow` to use the shipped modules, or pass the index of the selected modules to `applyPatchLayers`.
- An invalid reviewer setting now reports the file and line of the bad value first. If the value names an unknown skill, step or rank, the line where the reviewer is defined follows.
- Errors in raise rules and in `selection`, `choices` and `release` now have the codes listed in [Review policy](#review-policy). If a workflow has several faults, Dandori may now report a different one first. The operation at the start of a message is the last one applied, not always the cause.
- Another module can now declare a workflow field named `raiseRules`, or step fields named `selection`, `choices` or `release`, if the workflow does not select `default`. The module decides what the field means. Changing the owner does not change existing records.
- A callback that may read `default` settings now gets the `raiseRules`, `selection`, `choices` and `release` that the workflow sets, including empty lists. It got `null` before. Do not test these settings for `null` to find out whether `default` is selected. Declare the dependency in `depends` instead.
- A Dart host that builds a `Workflow` sets the raise rules in `extensions['default']['raiseRules']`, as a list of maps with the YAML keys. A list in `scopedExtensions['default']['raiseRules']['']` takes precedence. Copy `levels` and `triageTriggers` too, because Dandori checks the rules against them, even if no guard uses the rules. A blank `level` or `trigger` fails even if one of those lists has an entry with that blank ID.
- A host that copies a `Workflow` must copy both `extensions` and `scopedExtensions`.
- The host sets the step settings in `scopedExtensions['default']`. The first key is the setting name and the second is the path `steps[id=ID]`. `choices` is a list of `{'id': ...}` maps. Dandori checks every supplied value, including `null`, when it validates the workflow. List each step with such a setting in `Workflow.steps` as well as in `KindSpec.stepsByStatus`. A path that names no step in `Workflow.steps` fails with `review.unknown_step`.

### Moved Dart model members

Fields owned by shipped modules moved out of the core `Workflow` model into module extensions (`workflow.extension(moduleId, key, path: ...)`):

| Removed Dart member | Replacement |
| --- | --- |
| `Workflow.reviewCycles` (and constructor param) | `workflow.extension('cycles', 'reviewCycles')` (map keyed by cycle ID) |
| `Workflow.reviewers` (and constructor param) | `workflow.extension('default', 'reviewers')` (list of reviewer maps with `id`, `skill` and `attachments`) |
| `Workflow.reviewerById(id)` | Filter the `workflow.extension('default', 'reviewers')` list for the entry with `entry['id'] == id` |
| `Workflow.reviewersForStep(stepId)` | Filter the `workflow.extension('default', 'reviewers')` list for entries whose `attachments` list contains a map with `att['step'] == stepId` |
| `Workflow.raiseRules` (and constructor param) | `workflow.extension('default', 'raiseRules')` (list of rule maps with the YAML keys, or `null` if the workflow omits the field) |
| `StepSpec.cycle`, `StepSpec.roundLimit` | `workflow.extension('cycles', 'cycle', path: 'steps[id=<id>]')` and `'roundLimit'` |
| `StepSpec.selection`, `StepSpec.choices`, `StepSpec.release` (and constructor and `copyWith` params) | `workflow.extension('default', 'selection', path: 'steps[id=<id>]')`, `'choices'` (list of `{'id': ...}` maps) and `'release'` |
| `TransitionSpec.verdictRole` on a transition of a loaded workflow | `workflow.extension('default', 'verdictRole', path: 'transitions[id=<id>]')` (`'pass'` or `'request'`) |
| `KindSpec.testLock` (and constructor param), `TestLockSpec` | `workflow.extension('default', 'testLock', path: 'kinds[id=<kind>].formats[id=<format>]')` (map with the six keys in [Test locks](#test-locks)) |
| `KindSpec.acceptanceMinimum` (and constructor param) | `workflow.extension('default', 'acceptanceMinimum', path: 'kinds[id=<kind>].formats[id=<format>]')` (level ID, see [Proposal acceptance](#proposal-acceptance)) |
| `KindSpec.minWork`, `KindSpec.maxWork` (and constructor params) | `workflow.extension('default', 'minWork', path: 'kinds[id=<kind>].formats[id=<format>]')` and `'maxWork'` (integers, see [Rated work limits](#rated-work-limits)) |
| `KindSpec.generatedChildKind`, `KindSpec.generatedChildFormat` (and constructor params) | `workflow.extension('default', 'generatedChildKind', path: 'kinds[id=<kind>].formats[id=<format>]')` (kind ID) and `'generatedChildFormat'` (integer, see [Generated records](#generated-records)) |
| `ReplayResult.hasProposalAcceptance` | For approval, `proposalPolicyStateOf(graph, id)?.ownerAccepted` from `modules/default/proposal_policy.dart`. For permission to create child records, `ReplayResult.hasGrantedChildren` |
| `KindSpec.openQuestionsSection` | Find the section with `shapeId == 'openQuestions'` on `KindSpec.sections` |

These internal names moved to `lib/src/modules/default/`, so change the import:

- To `proposal_policy.dart` from `triage.dart`: `proposalPolicyStateKey`, `ProposalPolicyReplayState`, `proposalPolicyStateFor` and `proposalPolicyStateOf`.
- To `proposal_policy.dart` from `release.dart`: `checkBelowAcceptanceMinimum` and `augmentAcceptWithProposalPolicy`.
- To `cycles.dart` from `triage.dart`: `cyclesModuleId`, `CycleConfig`, `cycleConfigOf`, `stepCycleOf`, `stepRoundLimitOverrideOf`, `stepEffectiveRoundLimitOf` and `stepLegacyRoundsOf`.
- To `review_config.dart` from `triage.dart`: `defaultModuleId`, `reviewersOf`, `reviewersForStepOf` and `transitionVerdictRoleOf`.
- To `review_config.dart` from `core/workflow.dart`: `ReviewerSpec`, `ReviewerAttachmentSpec` and `RaiseRuleSpec`.
- To `verdict_role.dart` from `core/workflow.dart`: `VerdictRole`. `src/workflow.dart` still exports it.

`release.dart` no longer has `deriveGeneratedChildren`. Get the bound production from `registry.childProductionFor(workflow, kind, fields)` and pass it to `buildGeneratedChildren` in `guarded_commit.dart`. It returns the children and the receipt, or an `error` where the old function threw. `validateCandidateInGraph` now also checks that `extraCreated` can be repaired from the candidate.

Code that imports files under `src/` needs these changes for receipts. There are no exports under the old names, and `dandori.dart` exports the same names as before.

| Old name in `release.dart` | Replacement |
| --- | --- |
| `findReleaseReceipt`, `releasedChildIdsOf` | `readChildReceipt(registry, workflow, kind, item)` in `core/checks.dart`. It returns `null` if the format generates no records. Otherwise `receipt` is `null` if there is none, and `receipt.ids` has the IDs |
| `buildGeneratedChildren` | The same name in `guarded_commit.dart` |
| `reconstructPendingRelease` | `reconstructPendingChildren` in `guarded_commit.dart` |
| `reconstructMissingChildren` | None. Use the first of the `errors` that `reconstructPendingChildren` returns |
| `ReleaseIndex`, `IndexedReleaseRoot` | `ChildIndex` and `IndexedParent` in `graph.dart` |
| `indexReleaseReceipts` | `indexChildClaims` in `graph.dart` |
| `PendingRelease`, `inspectPendingReleases` | `pendingParents(index)` in `graph.dart`, which returns the `IndexedParent` entries |

- A `ChildProduction` now has two more members. `sourceField` is the field that a failure names when it has none of its own. `receipts` reads the evidence that `seal` wrote. Copy both when you copy a production. To keep the shipped receipts, use `releaseReceipts` from `release.dart`.
- `readChildReceipt` throws `ChildReceiptFailure` if the reader throws. Do not treat that as a parent without a receipt.
- `GuardedView` has `childIndex` in place of `releaseIndex`, as argument and as getter.
- `buildRegistryForModules` no longer refuses `releasePending`. If you call it yourself, call `validateWorkflow(workflow)` on the result to find the collision with `show`.

Some messages have new wording, also for the default workflow. Their codes, fields and locations are the same. Do not match on the text:

- The refusal to create a child by hand, `graph.generated_children_only`.
- The line about pending children in `show` without `--json`.
- The errors `release.wrong_parent`, `release.edited_root`, `release.pending`, `release.derivation_failed`, `release.digest_mismatch`, `release.count_mismatch` and `release.source_drift`, and `release.duplicate_id` when two parents claim one ID.
- The advice of `record.format` when Dandori cannot create the missing children.

`src/workflow.dart` now exports its own `TransitionSpec`, a subclass of the core type that adds the optional `verdictRole`. Constructor calls through that import work as before. A variable that receives transitions from a loaded workflow needs an inferred type, or the type from `core/workflow.dart`.

## Skills

`skills[]` pins each `id` to an exact `version` (`major.minor.patch`), relative `directory` and `sha256` (64 lowercase hex digits). Use forward slashes and no traversal. Resolve `SKILL.md` relative to the YAML layer supplying the directory. Its front matter `name` must match the ID. Hash the UTF-8 text with LF line endings. Review the content before [installing](recipes.md#install-workflow-skills).

## Providers

`providers[]` declares IDs, not executable paths. The caller grants an absolute executable for each provider with [--plugin](commands.md#host-options). Do not use a Windows batch file. Refer to a handler as `provider.name`. An executable runs with local permissions. Only grant programs you trust with the record contents.

A fresh process handles one call. It writes one JSON line `{"magic":"dandori","protocol":1}`, reads one request line, writes one reply and exits. A successful reply has `ok: true` and a `result`. Keep stdout free of other text. The default deadline is 10 seconds. Request and stdout limits are 1 MiB each; stderr is limited to 64 KiB.

- `describe` returns the provider ID and its checks, actions and optional approvals. Declare parameter names, types and required flags. Declare action outputs in `sections` and `evidence`.
- `check` returns a boolean `value` and can explain a refusal with `reason`. `action` returns `sections` and `evidence` mappings. Workflow `triggers[]` have `id`, `on` and ordered `actions[]`. Each action has `id`, `name`, optional `params` and declared `outputs`. Step triggers use `leave` or `enter`; transition triggers use `transition`. On a move, actions run in leave, transition, enter order. Undeclared or conflicting writes fail.
- `approve` must return `approved: true`, a nonblank `decisionId` and the exact `subject`, `channel`, `reference` and `owner` requested. Use [approval-request](commands.md#approval-request) to inspect the subject. A stale decision cannot approve a different revision.

A child's transition with `approvals` but no `approvalPurpose` needs the approval of the root record's owner. The subject names that owner, even if the child has its own. At a terminal the root owner must run the step, and the step's role must allow them. If the role is `effective-assignee` or `creator-pair` and names somebody else, declare an external channel too. The first one declared is the one hints suggest. On a root record, anyone with the step's role can approve at a terminal.

Dandori checks the snapshot again before committing changes after external work. A refusal cannot undo side effects in another system.

Next: [Try a custom workflow](custom-workflows.md) · [Command reference](commands.md)
