output "encoded_expression" {
  description = "Result of provider::terraform::encode_expr."
  value       = local.as_hcl
}

output "decoded_tfvars" {
  description = "Result of provider::terraform::decode_tfvars."
  value       = local.decoded
}
