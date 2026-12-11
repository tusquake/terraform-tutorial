package main

import rego.v1

# Policies are code, so they get tests. Run with:  conftest verify -p policy
# Each test feeds a tiny fake plan to the rules.

good_plan := {"resource_changes": [{
	"address": "google_storage_bucket.ok",
	"type": "google_storage_bucket",
	"change": {
		"actions": ["create"],
		"after": {
			"location": "US-CENTRAL1",
			"uniform_bucket_level_access": true,
			"public_access_prevention": "enforced",
			"labels": {"owner": "a", "cost_center": "b"},
		},
	},
}]}

test_good_bucket_passes if {
	count(deny) == 0 with input as good_plan
}

test_missing_label_is_denied if {
	bad := json.patch(good_plan, [{"op": "remove", "path": "/resource_changes/0/change/after/labels/owner"}])
	count(deny) == 1 with input as bad
}

test_wrong_region_is_denied if {
	bad := json.patch(good_plan, [{"op": "replace", "path": "/resource_changes/0/change/after/location", "value": "EUROPE-WEST1"}])
	count(deny) == 1 with input as bad
}

test_delete_only_warns if {
	plan := {"resource_changes": [{
		"address": "google_storage_bucket.old",
		"type": "google_storage_bucket",
		"change": {"actions": ["delete"], "after": null},
	}]}
	count(warn) == 1 with input as plan
	count(deny) == 0 with input as plan
}
