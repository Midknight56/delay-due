# Privacy

Delay Due stores your workspace on your device. You choose what to sync and what to send to a model.

## What the app stores

Your device holds your workspace, settings, consent choices, pending changes, saved copies, and job data.
The ledger records the feature, where the model ran, the model name, the time, the duration, and the number of bytes sent. The ledger holds no text.
What goes up keeps your last 50 model sends on this device. It shows what you sent and its size. For claim letters and second readings, it shows the case facts or notice words sent and describes the request.

The app signs you in as a guest. You can link a Google account under **More**, **Account**.
When **Sync my data** is on, your workspace and job status are saved in your account in Google Cloud Firestore.
Evidence notes are part of your workspace and can sync with it. Evidence photos stay on the device where you saved them.
Job status includes the kind, state, size, tries, model position, last error code, times, a random device identifier, and a reference to the request on that device.
The request text and attachments stay on the device during sync. The workspace record contains its identifier, schema version, name, revision, and creation and update times.

## What goes up

A model on your device works locally. Cloud help is available to people 18 or older in these countries and territories, outside the EEA, Switzerland, and the United Kingdom:

United States, Canada, Australia, New Zealand, Jamaica, Albania, Algeria, American Samoa, Andorra, Angola, Anguilla, Antarctica, Antigua and Barbuda, Argentina, Armenia, Aruba, Azerbaijan, Bahamas, Bahrain, Bangladesh, Barbados, Belize, Benin, Bermuda, Bhutan, Bolivia, Bosnia and Herzegovina, Botswana, Brazil, British Indian Ocean Territory, British Virgin Islands, Brunei, Burkina Faso, Burundi, Cabo Verde

Cambodia, Cameroon, Caribbean Netherlands, Cayman Islands, Central African Republic, Chad, Chile, Christmas Island, Cocos (Keeling) Islands, Colombia, Comoros, Cook Islands, Costa Rica, Curaçao, Côte d'Ivoire, Democratic Republic of the Congo, Djibouti, Dominica, Dominican Republic, Ecuador, Egypt, El Salvador, Equatorial Guinea, Eritrea, Eswatini, Ethiopia, Falkland Islands (Islas Malvinas), Faroe Islands, Fiji, Gabon, The Gambia, Georgia, Ghana, Gibraltar, Greenland

Grenada, Guam, Guatemala, Guernsey, Guinea, Guinea-Bissau, Guyana, Haiti, Heard Island and McDonald Islands, Honduras, India, Indonesia, Iraq, Isle of Man, Israel, Japan, Jersey, Jordan, Kazakhstan, Kenya, Kiribati, Kosovo, Kuwait, Kyrgyzstan, Laos, Lebanon, Lesotho, Liberia, Libya, Madagascar, Malawi, Malaysia, Maldives, Mali, Marshall Islands

Mauritania, Mauritius, Mexico, Micronesia, Moldova, Monaco, Mongolia, Montenegro, Montserrat, Morocco, Mozambique, Namibia, Nauru, Nepal, New Caledonia, Nicaragua, Niger, Nigeria, Niue, Norfolk Island, North Macedonia, Northern Mariana Islands, Oman, Pakistan, Palau, Palestine, Panama, Papua New Guinea, Paraguay, Peru, Philippines, Pitcairn Islands, Puerto Rico, Qatar, Republic of the Congo

Rwanda, Saint Barthélemy, Saint Helena, Ascension and Tristan da Cunha, Saint Kitts and Nevis, Saint Lucia, Saint Pierre and Miquelon, Saint Vincent and the Grenadines, Samoa, San Marino, Saudi Arabia, Senegal, Serbia, Seychelles, Sierra Leone, Singapore, Solomon Islands, Somalia, South Africa, South Georgia and the South Sandwich Islands, South Korea, South Sudan, Sri Lanka, Sudan, Suriname, Syria, São Tomé and Príncipe, Taiwan, Tajikistan, Tanzania, Thailand, Timor-Leste, Togo, Tokelau, Tonga, Trinidad and Tobago

Tunisia, Turkmenistan, Turks and Caicos Islands, Tuvalu, Türkiye, U.S. Virgin Islands, Uganda, Ukraine, United Arab Emirates, United States Minor Outlying Islands, Uruguay, Uzbekistan, Vanuatu, Vatican City, Venezuela, Vietnam, Wallis and Futuna, Western Sahara, Yemen, Zambia, Zimbabwe.
**What goes up** shows what a request sends before you approve it. Second reader can reuse an earlier approval for the same notice and instructions. Files need consent for each send.
Google runs the cloud service. It may use sent content to improve its products. Do not send personal or confidential content.
App Check verifies that cloud requests come from the app.

## Delete your data

Open **More**, then **Delete my data**. Type "Delete my data" to confirm. You can delete local data and, when sync is on, the data in your account.
Account deletion removes the guest account too. If deletion stops part way, the app resumes it when it next opens.

## Events

The app holds up to 500 events in memory while it is open. It never saves or sends them. Google Analytics is off.
Events contain only fixed values, app feature names, or whole numbers from 0 to 999. They contain no personal details, text you typed, times of day, or identifiers for you or your device.

Event names and their allowed values follow.

- `tour_start` carries skipped (0, 1).
- `tour_end` carries skipped (0, 1).
- `workspace_create` has no values.
- `model_get_start` carries platform (web, android), ok (0, 1).
- `model_get_end` carries platform (web, android), ok (0, 1).
- `model_state` carries platform (web, android, ios), state (no_api, unavailable, downloadable, downloading, available, error).
- `preview_send` carries feature (a feature name of this app), kind (text, photo, pdf).
- `preview_not_now` carries feature (a feature name of this app), kind (text, photo, pdf).
- `cloud_switch` carries on (0, 1).
- `sync_switch` carries on (0, 1).
- `consent_start` carries feature (a feature name of this app), kind (text, photo, pdf), result (send, not_now, cancel).
- `consent_end` carries feature (a feature name of this app), kind (text, photo, pdf), result (send, not_now, cancel).
- `save_copy_start` carries ok (0, 1).
- `save_copy_end` carries ok (0, 1).
- `restore_start` carries ok (0, 1).
- `restore_end` carries ok (0, 1).
- `wait_cloud_shown` carries feature (a feature name of this app).
- `job_wait` carries kind (task), reason (schema, not_json, empty, ids, digits, personal, length, paragraphs, words, unknown_slot, missing_slot, forbidden, stale, offline, http_429, http_503, http_401, http_403, http_413, check_failed, unknown).
- `job_done` carries kind (task), reason (schema, not_json, empty, ids, digits, personal, length, paragraphs, words, unknown_slot, missing_slot, forbidden, stale, offline, http_429, http_503, http_401, http_403, http_413, check_failed, unknown).
- `job_fail` carries kind (task), reason (schema, not_json, empty, ids, digits, personal, length, paragraphs, words, unknown_slot, missing_slot, forbidden, stale, offline, http_429, http_503, http_401, http_403, http_413, check_failed, unknown).
- `link_start` carries provider (google, apple), ok (0, 1), choice (account, this).
- `link_end` carries provider (google, apple), ok (0, 1), choice (account, this), reason (blocked, cancelled, failed).
- `sign_out_start` carries ok (0, 1).
- `sign_out_end` carries ok (0, 1).
- `delete_data_start` carries ok (0, 1).
- `delete_data_end` carries ok (0, 1).
- `check_reject` carries feature (a feature name of this app), reason (schema, not_json, empty, ids, digits, personal, length, paragraphs, words, unknown_slot, missing_slot, forbidden, stale, offline, http_429, http_503, http_401, http_403, http_413, check_failed, unknown).
- On Android, a rejected claim letter uses `check_reject` with a fixed reason. These are `schema` for the wrong answer format, `empty` for a blank subject or body, `unknown_slot` for an unrecognized placeholder or leftover brace, `missing_slot` for a missing placeholder, `forbidden` for an internal field name or remaining word dash, and `check_failed` for an answer from the wrong source. The event contains no letter text.
- `error_shown` carries code (offline, http_429, http_503, http_401, http_403, http_413, check_failed, unknown, device_busy, device_quota, save_failed).
- `workspace_create_start` has no values.
- `workspace_create_end` carries result (success, failed, cancelled, blocked).
- `workspace_edit_start` has no values.
- `workspace_edit_end` carries result (success, failed, cancelled, blocked).
- `sync_change_start` carries on (0, 1).
- `sync_change_end` carries on (0, 1), result (success, failed, cancelled, blocked).
- `archive_start` carries action (save, restore).
- `archive_end` carries action (save, restore), result (success, failed, cancelled, blocked).
- `job_action_start` carries action (retry, cancel), kind (task).
- `job_action_end` carries action (retry, cancel), kind (task), result (success, failed, cancelled, blocked).
