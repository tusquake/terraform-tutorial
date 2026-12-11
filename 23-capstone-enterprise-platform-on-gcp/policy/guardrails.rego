# Run with: conftest test plan.json --policy policy
# plan.json comes from: terraform show -json tfplan > plan.json
package main

import rego.v1

# Rule 1: no firewall may be open to the whole internet.
deny contains msg if {
	some rc in input.resource_changes
	rc.type == "google_compute_firewall"
	rc.change.after.source_ranges[_] == "0.0.0.0/0"
	msg := sprintf("%s allows 0.0.0.0/0", [rc.address])
}

# Rule 2: every bucket must enforce uniform bucket-level access.
deny contains msg if {
	some rc in input.resource_changes
	rc.type == "google_storage_bucket"
	rc.change.after.uniform_bucket_level_access != true
	msg := sprintf("%s must set uniform_bucket_level_access = true", [rc.address])
}

# Rule 3: flag any plan that deletes something without recreating it.
deny contains msg if {
	some rc in input.resource_changes
	"delete" in rc.change.actions
	not "create" in rc.change.actions
	msg := sprintf("%s would be destroyed", [rc.address])
}
