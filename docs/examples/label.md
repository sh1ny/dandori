# Name the export format on the button

## Why

The report page says Export without telling readers what file they will get.

## What

Change the English label to Export CSV. Keep the download unchanged.

## Risk

Users: People downloading reports.
Threats: A misleading label could make someone expect the wrong format.
Scale: One button on the reports page.
Good enough: The label fits at the narrowest supported width.

## Plan

Change the label, check the narrow layout and download a report.

## Design

### [triage] Scope

components: no | reports.html:24 | Only the button text changes.
state: no | reports.html:24 | No stored values change.
concurrency: no | reports.html:24 | The click handler stays the same.
boundary: no | reports.html:24 | The request stays the same.
volume: no | reports.html:24 | The label is constant.
harm: no | reports.html:24 | The action still downloads the same file.

### [context] Report downloads

The only download format is CSV.

### [decisions] Button text

Use Export CSV so readers see the format before clicking.

## Acceptance

- The button reads Export CSV without clipping at 320 pixels.
- Clicking it downloads the same CSV as before.

## Open questions

None.

## Notes

The file location describes the practice project.
