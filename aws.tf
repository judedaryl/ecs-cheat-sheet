provider "aws" {
  region = "us-east-2"
}

terraform {
  backend "s3" {
    bucket       = "BUCKETZ"
    key          = "AKEY/BLABLA/something.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "5.99.1"
    }
  }
}
