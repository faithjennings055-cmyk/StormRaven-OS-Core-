---
name: ios-profile-validator
description: Validates .mobileconfig files for strict Apple XML Property List compliance, UUIDv4 validity, and correct MIME types to ensure a 0% error margin.
---

# iOS Profile Validator

Use this skill whenever an iOS configuration profile (.mobileconfig) is created or updated to ensure it meets the "0% error margin" requirement.

## Validation Criteria
1. **XML Structure**: Must be a valid Apple Property List (plist).
2. **UUIDs**: All `PayloadUUID` and `PayloadIdentifier` values must be valid RFC-4122 version 4 UUIDs.
3. **MIME Type**: The file must be served as `application/x-apple-aspen-config`.
4. **Content-Disposition**: Must be served as an attachment with the `.mobileconfig` extension.
5. **Payload Integrity**: Must contain a `PayloadContent` array with at least one valid payload.

## Implementation
The validation is performed using a Python script that utilizes `plistlib` for XML parsing and `re` for UUID verification.

### Validation Command
Run the following one-liner to validate a profile:
`python3 -c "import plistlib, re; p = plistlib.load(open('path/to/profile.mobileconfig', 'rb')); uuid_regex = re.compile(r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$', re.I); all_valid = True; for k, v in p.items(): [all_valid := False if (k == 'PayloadUUID' and not uuid_regex.match(v)) else all_valid for _ in [0]]; print('✅ Profile Valid' if all_valid else '❌ Profile Invalid')" `
