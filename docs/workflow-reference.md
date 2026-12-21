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
| `set` | Replace an existing scalar with one of the same type. `id`, `type` and `schema` are immutable. |
| `append` | Add a mapping with a new `id` to a supported ID list. The list can be omitted in the base. |
| `remove` | Select one existing list member by ID. Omit `value`. |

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
| `readSteps[]` | `id`, read handler `step` and permitted `steps`. Top-level `readCommands[]` maps `id`, `command`, `step` and optional `options` to that handler. |
| `designProfile`, `ratingField` | Profile ID and custom rating field ID. See [review policy](#review-policy). |

## Steps and transitions

`steps[]` maps `id` and `formatRef` to a stored `status`. Use `terminal: true` for a final step. Optional `role` tells the engine how to interpret `active`, `blocked`, `done` or `dropped`. A `skill` names an instruction set. Review steps can set `selection`, `choices`, `roundLimit` and `release`.

`transitions[]` declares `id`, CLI `command`, `actor` and ordered `edges`. Actor values are `author`, `reviewer`, `owner`, `assignee`, `authorOrOwner` and `directPerson`. Owner and direct-person actions exclude agents. Use a guard such as `distinctReviewer` when a reviewer must be independent.

- `edges[]`: give each edge an `id`, `from` step and `to` step, or use `restoreBeforeBlock: true` instead of `to`. The first eligible edge wins. `gates` lists gate IDs. `loop` names a counter in `loops[]` with `id` and positive integer `limit`. Every cycle needs a bound.
- `gates[].checks[]`: each gate has an `id` and ordered checks. Each check has `id`, handler `name` and optional scalar `params` mapping. All must pass. Quote a negated name such as `"!desk.closed"`. False can select a later edge; a handler error stops the operation. Transition `guards[]` use the same binding fields and can refuse the write.
- `requiredFields` and `bootstrapExtraFields` list evidence IDs. `lockEffect` is `none`, `computeAndSet`, `clear` or `retain`. `verdictRole` is `pass` or `request`. `writesSections` lists writable section IDs; `adviceSection` selects the destination for advice.
- `setsBlocked`, `recordsAuthorship` and `grantsChildren` mark special effects. `suggest: false` hides an action from suggestions. `successNote` supplies a message. `approvals[]` pairs a channel `id` with its `provider`.
- `evidenceFields[]` defines `id` and `kind`. Choose `nonblankText`, `structuredJson`, `constantString` (with `constantValue`), `passPosition`, `locksMap`, `orderedSectionList` or `editSectionTarget`. `cliOption` gives the option name without dashes; `placeholder` labels its value in help.

## Review policy

**Migrating a custom workflow to named cycles (proposed).** If your workflow defines review steps, add a top-level `reviewCycles` map when you upgrade to the named-cycle release. For example:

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

## Skills

`skills[]` pins each `id` to an exact `version` (`major.minor.patch`), relative `directory` and `sha256` (64 lowercase hex digits). Use forward slashes and no traversal. Resolve `SKILL.md` relative to the YAML layer supplying the directory. Its front matter `name` must match the ID. Hash the UTF-8 text with LF line endings. Review the content before [installing](recipes.md#install-workflow-skills).

## Providers

`providers[]` declares IDs, not executable paths. The caller grants an absolute executable for each provider with [--plugin](commands.md#host-options). Do not use a Windows batch file. Refer to a handler as `provider.name`. An executable runs with local permissions. Only grant programs you trust with the record contents.

A fresh process handles one call. It writes one JSON line `{"magic":"dandori","protocol":1}`, reads one request line, writes one reply and exits. A successful reply has `ok: true` and a `result`. Keep stdout free of other text. The default deadline is 10 seconds. Request and stdout limits are 1 MiB each; stderr is limited to 64 KiB.

- `describe` returns the provider ID and its checks, actions and optional approvals. Declare parameter names, types and required flags. Declare action outputs in `sections` and `evidence`.
- `check` returns a boolean `value` and can explain a refusal with `reason`. `action` returns `sections` and `evidence` mappings. Workflow `triggers[]` have `id`, `on` and ordered `actions[]`. Each action has `id`, `name`, optional `params` and declared `outputs`. Step triggers use `leave` or `enter`; transition triggers use `transition`. On a move, actions run in leave, transition, enter order. Undeclared or conflicting writes fail.
- `approve` must return `approved: true`, a nonblank `decisionId` and the exact `subject`, `channel`, `reference` and `owner` requested. Use [approval-request](commands.md#approval-request) to inspect the subject. A stale decision cannot approve a different revision.

Dandori checks the snapshot again before committing changes after external work. A refusal cannot undo side effects in another system.

Next: [Try a custom workflow](custom-workflows.md) · [Command reference](commands.md)
