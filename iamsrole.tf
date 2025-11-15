# IAM role trust relationship allowing EC2 to assume this role
resource "aws_iam_role" "ec2_role" {
  name = "terraform-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

# Attach a managed policy (e.g., read-only access)
resource "aws_iam_role_policy_attachment" "ec2_role_attach" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ReadOnlyAccess"
}

# Or you can create your own inline policy if you want specific permissions
# resource "aws_iam_policy" "custom_policy" {
#   name        = "custom-ec2-policy"
#   description = "Custom policy for EC2 instance"
#   policy      = file("path_to_policy.json") # or inline jsonencode(...)
# }
#
# resource "aws_iam_role_policy_attachment" "custom_attach" {
#   role       = aws_iam_role.ec2_role.name
#   policy_arn = aws_iam_policy.custom_policy.arn
# }


resource "aws_iam_instance_profile" "ec2_instance_profile" {
  name = "terraform-ec2-instance-profile"
  role = aws_iam_role.ec2_role.name
}

