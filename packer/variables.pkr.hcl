variable "build_version" {
  type        = string
  description = "Build version"
  default     = "noversion"
}

variable "root_disk_password" {
  type      = string
  sensitive = true
  default   = "hello"
}

# For secure boot see https://discuss.hashicorp.com/t/building-uefi-images-with-qemu-kvm/18061
variable "efi_firmware_code" {
  type    = string
  default = "/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd"
}

variable "efi_firmware_vars" {
  type    = string
  default = "/usr/share/edk2/x64/OVMF_VARS.4m.fd"
}
