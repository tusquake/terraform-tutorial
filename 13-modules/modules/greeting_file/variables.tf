variable "file_name" {
  description = "File name without the .txt ending."
  type        = string
}

variable "greeting" {
  description = "The greeting word, for example Hello."
  type        = string
  default     = "Hello"
}

variable "who" {
  description = "Who we are greeting."
  type        = string
}

variable "shout" {
  description = "If true, the text is made UPPER CASE."
  type        = bool
  default     = false
}
