import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

EXPECTED_OPERATIONS = {
    "/healthz": {"GET"},
    "/readyz": {"GET"},
    "/metrics": {"GET"},
    "/v1/config": {"GET"},
    "/.well-known/apple-app-site-association": {"GET"},
    "/.well-known/assetlinks.json": {"GET"},
    "/join/{token}": {"GET"},
    "/api/openapi.yaml": {"GET"},
    "/docs": {"GET"},
    "/v1/me": {"GET", "PATCH", "DELETE"},
    "/v1/devices/{installationId}": {"PUT", "DELETE"},
    "/v1/groups": {"POST"},
    "/v1/groups/{id}": {"PATCH", "DELETE"},
    "/v1/groups/{id}/members": {"POST"},
    "/v1/groups/{id}/members/{userId}": {"DELETE"},
    "/v1/groups/{id}/members/me": {"PATCH"},
    "/v1/groups/{id}/invites": {"GET", "POST"},
    "/v1/groups/{id}/invites/{inviteId}": {"DELETE"},
    "/v1/invites/{token}": {"GET"},
    "/v1/invites/{token}/accept": {"POST"},
    "/v1/expenses": {"POST"},
    "/v1/expenses/{id}": {"PATCH", "DELETE"},
    "/v1/settlements": {"POST"},
    "/v1/settlements/{id}": {"PATCH", "DELETE"},
    "/v1/expenses/{id}/comments": {"POST"},
    "/v1/comments/{id}": {"PATCH", "DELETE"},
    "/v1/sync": {"GET"},
    "/v1/sync/bootstrap": {"GET"},
    "/v1/groups/{id}/snapshot": {"GET"},
    "/v1/activity": {"GET"},
    "/v1/sync/watch": {"GET"},
}

REQUIRED_SCHEMAS = {
    "Problem",
    "ErrorField",
    "Config",
    "AuthConfig",
    "Limits",
    "NotificationPrefs",
    "Profile",
    "PublicProfile",
    "Group",
    "GroupWithMemberships",
    "GroupMember",
    "Expense",
    "ExpensePayer",
    "ExpenseSplit",
    "Settlement",
    "Comment",
    "Activity",
    "Device",
    "DeletedEntity",
    "InvitePreview",
    "InviteListResponse",
    "InviteCreateResponse",
    "InviteAcceptResponse",
    "InviteCreateRequest",
    "UpdateMeRequest",
    "CreateGroupRequest",
    "UpdateGroupRequest",
    "CreateExpenseRequest",
    "UpdateExpenseRequest",
    "CreateSettlementRequest",
    "UpdateSettlementRequest",
    "CreateCommentRequest",
    "UpdateCommentRequest",
    "AddGroupMemberRequest",
    "UpdateMyMembershipRequest",
    "RegisterDeviceRequest",
    "SyncPullResponse",
    "SyncChange",
    "BootstrapResponse",
    "SnapshotResponse",
    "ActivityListResponse",
}

REQUIRED_RESPONSES = {
    "BadRequest",
    "Unauthorized",
    "Forbidden",
    "NotFound",
    "Conflict",
    "Gone",
    "PayloadTooLarge",
    "UnprocessableEntity",
    "RateLimited",
    "InternalError",
    "ServiceUnavailable",
}


def subsection(text, name):
    match = re.search(
        rf"(?ms)^  {re.escape(name)}:\n(.*?)(?=^  [A-Za-z0-9_]+:|\Z)", text
    )
    if not match:
        return ""
    return match.group(1)


def parse_operations(text):
    operations = []
    in_paths = False
    path = None
    current = None
    for line in text.splitlines():
        if line == "paths:":
            in_paths = True
            continue
        if in_paths and line and not line.startswith(" "):
            break
        if not in_paths:
            continue
        path_match = re.match(r"^  (/\S*):\s*$", line)
        if path_match:
            path = path_match.group(1)
            current = None
            continue
        method_match = re.match(
            r"^    (get|post|put|patch|delete):\s*$", line
        )
        if method_match and path is not None:
            current = [path, method_match.group(1).upper(), []]
            operations.append(current)
            continue
        if current is not None:
            current[2].append(line)
    return operations


class OpenApiV0Test(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = (ROOT / "api/openapi.yaml").read_text()

    def test_openapi_version_and_complete_path_set(self):
        self.assertIn("openapi: 3.1.0", self.text)
        paths = set(re.findall(r"(?m)^  (/\S*):\s*$", self.text))
        self.assertEqual(paths, set(EXPECTED_OPERATIONS))

    def test_every_operation_is_documented_and_mutations_have_idempotency_key(self):
        operation_ids = re.findall(r"(?m)^\s+operationId:\s+(\w+)\s*$", self.text)
        self.assertEqual(len(operation_ids), len(set(operation_ids)))
        expected_operation_count = sum(
            len(methods) for methods in EXPECTED_OPERATIONS.values()
        )
        self.assertEqual(len(operation_ids), expected_operation_count)

        mutation_count = sum(
            1
            for methods in EXPECTED_OPERATIONS.values()
            for method in methods
            if method in {"POST", "PUT", "PATCH", "DELETE"}
        )
        key_refs = self.text.count(
            "$ref: '#/components/parameters/IdempotencyKey'"
        )
        self.assertEqual(key_refs, mutation_count)

        invites = re.search(
            r"(?ms)^  /v1/groups/\{id\}/invites:\n(.*?)(?=^  /|\Z)", self.text
        )
        self.assertIsNotNone(invites)
        self.assertIn("operationId: listInvites", invites.group(1))
        self.assertIn("operationId: createInvite", invites.group(1))

    def test_no_stale_stubs_and_every_mutation_documents_422(self):
        operations = parse_operations(self.text)
        mutation_methods = {"POST", "PUT", "PATCH", "DELETE"}
        mutations = [op for op in operations if op[1] in mutation_methods]
        self.assertTrue(mutations)

        self.assertNotRegex(self.text, r"(?m)^\s+'501':")
        self.assertNotIn("NotImplemented", self.text)
        self.assertNotIn("not_implemented", self.text)

        for path, method, lines in operations:
            block = "\n".join(lines)
            if method in mutation_methods:
                self.assertRegex(
                    block,
                    r"(?m)^        '422':\n          \$ref: '#/components/responses/UnprocessableEntity'$",
                    f"{method} {path} missing 422 UnprocessableEntity response",
                )
            if path == "/v1/me" and method == "GET":
                self.assertIn("'404':", block)

    def test_components_problem_and_invite_constraints(self):
        schemas_block = subsection(self.text, "schemas")
        schemas = set(re.findall(r"(?m)^    ([A-Za-z0-9_]+):\s*$", schemas_block))
        self.assertTrue(REQUIRED_SCHEMAS.issubset(schemas), REQUIRED_SCHEMAS - schemas)

        responses_block = subsection(self.text, "responses")
        responses = set(
            re.findall(r"(?m)^    ([A-Za-z0-9_]+):\s*$", responses_block)
        )
        self.assertTrue(REQUIRED_RESPONSES.issubset(responses), REQUIRED_RESPONSES - responses)
        self.assertIn(
            "    IdempotencyKey:\n",
            subsection(self.text, "parameters"),
        )

        problem = re.search(
            r"(?ms)^    Problem:\n(.*?)(?=^    [A-Za-z0-9_]+:|\Z)", schemas_block
        )
        self.assertIsNotNone(problem)
        self.assertNotRegex(problem.group(1), r"(?m)^        current:")
        self.assertIn("https://teilo.app/problems/", problem.group(1))
        self.assertNotIn("not_implemented", problem.group(1))
        self.assertIn("idempotency_key_reused", problem.group(1))
        self.assertIn("conflict_version", problem.group(1))

        preview = re.search(
            r"(?ms)^    InvitePreview:\n(.*?)(?=^    [A-Za-z0-9_]+:|\Z)", schemas_block
        )
        self.assertIsNotNone(preview)
        self.assertIn("maxItems: 8", preview.group(1))
        self.assertIn("member_count:", preview.group(1))
        self.assertIn("PublicProfile", preview.group(1))

        invite_item = re.search(
            r"(?ms)^    InviteListItem:\n(.*?)(?=^    [A-Za-z0-9_]+:|\Z)", schemas_block
        )
        self.assertIsNotNone(invite_item)
        for field in ("expires_at", "max_uses", "uses", "created_at"):
            self.assertIn(f"{field}:", invite_item.group(1))
        self.assertNotIn("token:", invite_item.group(1))
        self.assertNotIn("url:", invite_item.group(1))

        self.assertIn("Idempotency-Key", (ROOT / "api/README.md").read_text())
        self.assertIn("make api-generate", (ROOT / "api/README.md").read_text())
