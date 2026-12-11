package main

import rego.v1

# Policies run against the JSON from:  terraform show -json tfplan
# conftest looks for the rules named deny, violation and warn in package main.

allowed_locations := {"US-CENTRAL1", "US-EAST1", "US"}

required_labels := {"owner", "cost_center"}

# Every resource the plan wants to create or update (not delete, not no-op).
changing_buckets contains rc if {
	some rc in input.resource_changes
	rc.type == "google_storage_bucket"
	some action in rc.change.actions
	action in {"create", "update"}
}

deny contains msg if {
	some rc in changing_buckets
	rc.change.after.uniform_bucket_level_access != true
	msg := sprintf("%s: uniform_bucket_level_access must be true", [rc.address])
}

deny contains msg if {
	some rc in changing_buckets
	rc.change.after.public_access_prevention != "enforced"
	msg := sprintf("%s: public_access_prevention must be 'enforced'", [rc.address])
}

deny contains msg if {
	some rc in changing_buckets
	not upper(rc.change.after.location) in allowed_locations
	msg := sprintf("%s: location %s is not in the allowed list", [rc.address, rc.change.after.location])
}

deny contains msg if {
	some rc in changing_buckets
	some label in required_labels
	not has_label(rc, label)
	msg := sprintf("%s: missing required label '%s'", [rc.address, label])
}

has_label(rc, label) if {
	rc.change.after.labels[label]
}

# A warning does not fail the run. It tells a human to look twice.
warn contains msg if {
	some rc in input.resource_changes
	"delete" in rc.change.actions
	msg := sprintf("%s: will be destroyed (actions: %v)", [rc.address, rc.change.actions])
}
