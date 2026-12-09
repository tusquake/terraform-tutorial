# ---------- count: make N copies ----------
resource "local_file" "counted" {
  count    = 3
  filename = "${path.module}/out/counted-${count.index}.txt"
  content  = "I am copy number ${count.index}"
}

# ---------- count as an on/off switch ----------
resource "local_file" "extra" {
  count    = var.create_extra ? 1 : 0
  filename = "${path.module}/out/extra.txt"
  content  = "I only exist when create_extra is true"
}

# ---------- for_each: one resource per map entry ----------
resource "local_file" "each" {
  for_each = var.files
  filename = "${path.module}/out/${each.key}"
  content  = each.value
}

# ---------- dynamic block: repeat a nested block ----------
# archive_file has a nested block called "source". We want one per part.
data "archive_file" "bundle" {
  type        = "zip"
  output_path = "${path.module}/out/bundle.zip"

  dynamic "source" {
    for_each = var.bundle_parts
    content {
      filename = source.value.filename
      content  = source.value.content
    }
  }
}
