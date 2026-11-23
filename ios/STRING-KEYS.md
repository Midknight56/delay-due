# iOS shell string keys

New keys and workspace wording for the shared string table. The iOS bundle supplies these values while the shared table is being prepared.

| Key | English text |
| --- | --- |
| `app.name` | Delay Due |
| `tab.home` | Home |
| `home.placeholder` | Your workspace is ready. |
| `tour.1.title` | Start a workspace |
| `tour.1.line` | Give your workspace a name to get started. |
| `tour.2.title` | Model help |
| `tour.2.line_model` | You can try the on-device model in More. |
| `tour.2.line_none` | You can check model availability in More. |
| `tour.3.title` | Choose what goes up |
| `tour.3.line` | Your workspace stays on this device until you turn on sync. |
| `setup.title` | Your workspace |
| `setup.name` | Workspace name |
| `setup.name_hint` | Studio |
| `setup.name_required` | Enter a workspace name. |
| `setup.name_too_long` | Use 120 characters or fewer. |
| `setup.save_failed` | The workspace could not be saved. Try again. |
| `setup.start` | Start my workspace |
| `more.link_blocked` | Your browser closed the Google window. Allow popups for this site, then try again. |
| `more.collision` | This Google account already has a workspace. |
| `more.collision_row` | {n} records, saved {date} |
| `more.collision_row_new` | {n} records |
| `more.use_account` | Use account workspace |
| `more.use_account_note` | Save this device's workspace to Older workspaces, then open the account workspace. |
| `more.keep_this` | Keep this workspace |
| `more.keep_this_note` | Keep this device's workspace here and stay signed in as you are. |
| `more.older` | Older workspaces |
| `more.older_row` | {name}, saved {date} |
| `more.delete` | Delete my data |
| `more.sync` | Sync my workspace |
| `more.sync_line` | With sync off, your workspace stays on this device. |
| `more.sync_on_line` | Your workspace will be saved to your account. |
| `more.copy_line` | Save the workspace to a file. |
| `more.copy_holds` | The copy contains your workspace. |
| `more.copy_none` | No older workspaces. |
| `privacy.local` | Your workspace stays on this device unless you enable sync. You can review model sends in What goes up and remove your data from More. |
| `restore.ready` | {name}, saved {date}. |
| `restore.kept` | Your current workspace is kept in Older workspaces. |
| `restore.bad` | This file could not be opened as a workspace copy. |
| `delete.step1` | Delete your data? |
| `delete.scope_local` | On this device, the workspace and its settings will be removed. |
| `delete.scope_cloud` | In your account, the synced workspace will be removed. |
| `delete.scope_archives` | {n} older {n\|workspace\|workspaces} kept on this device. |
| `up.sync_what` | {n} {n\|workspace\|workspaces} |
| `up.sync_on` | Sync my workspace is on. |
| `up.sync_off` | Sync my workspace is off. |
| `up.save_failed` | The send could not be saved. Try again. |
| `up.personal` | Remove personal details before sending. |
| `gate.test_prompt` | Describe a clear sky in one sentence. |
| `gate.debug_answer` | A clear sky has no visible clouds. |
| `gate.settings` | Open Settings |
| `ledger.probe` | Model check |
| `about.data` | Your workspace stays on this device until you enable sync in More. |
| `about.fonts` | Fonts use the SIL Open Font License 1.1. |
| `about.build` | {v}, build {n} |
| `common.on` | On |
| `common.off` | Off |
| `common.bytes` | {n} bytes |
| `conflict.line` | This workspace changed on another device. |
| `restore.keep` | Keep my workspace |
| `export.make` | Make a copy |

## Domain files the iOS shell reads

- `shared/tables/strings.domain.en.json` adds English string keys.
- `shared/tables/events.domain.json` adds allowed events and their parameters.
- `shared/schemas/workspace_fields.schema.json` adds workspace schema properties.

Missing files are treated as empty. A duplicate shell key, event name, or workspace field prevents startup and appears in the error.
