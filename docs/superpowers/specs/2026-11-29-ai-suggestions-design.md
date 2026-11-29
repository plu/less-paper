# AI suggestions

Issue: [#140](https://github.com/plu/less-paper/issues/140)

## Intent

paperless-ngx can ask its configured LLM for a document's metadata through
`GET /api/documents/{id}/ai_suggestions/`. The web UI offers it in the document detail view; the app
does not. This adds it to the document sheet, so a user can ask for suggestions while editing a
document and apply the ones they want.

## Goals

- One sparkles button in the document sheet's header, next to the ⋯ menu, when the server has AI
  enabled and the user can edit the document.
- It opens an **AI Suggestions** sheet that loads the suggestions with a visible loading state and
  lists every suggestion, grouped by field.
- Applying a suggestion stages it into the document sheet's form; nothing is written until the user
  taps Save there, and Reset undoes it.
- A suggested name that does not exist yet can be created, through the existing create form
  pre-filled with that name, and is applied once saved.

## Non-goals

- paperless's classic classifier, `GET /api/documents/{id}/suggestions/`. It belongs on another
  branch with a different UI.
- Suggestions anywhere but the document sheet: not in bulk edit, not on upload.
- "Apply all", and pre-selecting any suggestion.
- Choosing the model, or any other AI configuration. That lives on the server.

## Anti-goals

- Calling the endpoint without being asked. Each call can run a model on the server owner's
  hardware or bill.
- Finding out whether AI is enabled by calling the endpoint and catching its 400.
- A system `.alert` or `.confirmationDialog` (AGENTS.md).

## Design

### Is AI enabled?

`GET /api/ui_settings/` returns `settings.ai_enabled`, computed from the same `AIConfig` the endpoint
checks before answering 400. The web UI reads the same key. Servers that predate the feature (before
3.0) do not send it.

It is cached exactly like `auditlog_enabled`: an accessor on `UISettings.Settings`, a `@Shared`
file-storage key per server, written by `GetCurrentUserUseCase`, read through `ServerPermissions`.
Unlike the audit log, an **unknown value counts as disabled**: an absent key means the server is too
old to have the endpoint at all.

### Entry point

The document sheet's header gets a `sparkles` button left of the ⋯ menu, shown only when all of
these hold:

- the section is **Details**,
- the sheet is editable (`isEditable`: `change_document`, not an offline snapshot),
- `ai_enabled` is `true`.

### The AI Suggestions sheet

```
┌──────────────────────────────────────────┐
│  ✕            AI Suggestions             │
├──────────────────────────────────────────┤
│ TITLE                                    │
│   Design and Quality                  ○  │
│ CREATED                                  │
│   1 Mar 2024                          ○  │
│ CORRESPONDENT                            │
│   IKEA                                ●  │
│   + Create “IKEAs”                       │
│ DOCUMENT TYPE                            │
│   + Create “Fake LLM Document Type”      │
│ STORAGE PATH                             │
│   Furniture                           ○  │
│ TAGS                                     │
│   Furniture                           ☐  │
│   + Create “Fake LLM Tag”                │
└──────────────────────────────────────────┘
```

- **Grouped by field**, in form order: title, created date, correspondent, document type, storage
  path, tags. A group with nothing to show is hidden.
- **Existing suggestions** are the response's ID lists, resolved through the cached entity lists. An
  ID the cache does not have, because it is stale or the object is hidden from the user, is left
  out.
- **Selection** shows what is currently staged in the form, so a suggestion that already equals the
  staged value shows as selected. Nothing else starts selected.
  - Title, created date, correspondent, document type, storage path: radio. Tapping an unselected row
    stages it; tapping the selected row does nothing.
  - Tags: checkbox. Tapping toggles the tag in the staged set.
- **Create rows** (`+ Create “<name>”`) are the response's `suggested_*` names, shown only when the
  user may create that kind of object. Tapping one opens the existing create form, pre-filled with
  the name, on top of the AI sheet. Once saved, the new object is staged, and its row turns into an
  existing, selected suggestion.
- paperless can return the same name twice, as a fuzzy-matched ID and as a "create" name ("IKEA"
  and "IKEAs"). Both are shown, and the user decides.
- The sheet stays open while the user works through it, and closes with ✕.

### States

- **Loading** while the request runs. It takes seconds and can take minutes.
- **Empty**: "No suggestions for this document" when every group is hidden.
- **Error** with a Retry button. The message depends on the cause:
  - 400, AI not enabled: the server turned AI off since the flag was cached.
  - 403: no `change_document` on this particular document.
  - 503: the model timed out.
  - Any other failure: generic. paperless 3.0.5 answers a provider error with an HTML 500.
- Closing the sheet cancels the request.

### Errors over HTTP

paperless sends plain-text bodies with this endpoint's 400 and 403, and the API client decodes every
4xx body as JSON, so today those surface as decoding errors. The client changes so that a 4xx body
that is not an API error throws `APIError.unacceptableStatusCode(code)`, the error it already throws
for 5xx. The AI use case maps the status codes above onto its own error.

### Local development

`paperless-dev` runs with AI enabled against `docker/fake-llm/server.py`, a deterministic fake
model. AGENTS.md has the details, including markers that trigger the error paths.
