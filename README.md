# Network Terraform

複数プロジェクトで共有するAWS VPCとサブネットを管理するTerraformレポジトリです。SSM Parameter Storeを使用してVPC/サブネット情報を他プロジェクトと共有します。

## アーキテクチャ

```
                              Internet
                                  ▲
                                  │
                          Internet Gateway
                                  │
┌─────────────────────────────────┼───────────────────────────────┐
│                          VPC (172.32.0.0/16)                    │
│                                 │                               │
│  ┌──────────────────────────────┼─────────────────────────────┐ │
│  │   Public Subnet (AZ-a)       │    Public Subnet (AZ-c)     │ │
│  │     172.32.0.0/24            │      172.32.1.0/24          │ │
│  │                              │                             │ │
│  │      [NAT Gateway]───────────┘                             │ │
│  └───────────▲────────────────────────────────────────────────┘ │
│              │                                                  │
│  ┌───────────┼────────────────────────────────────────────────┐ │
│  │  Private Subnet (AZ-a)       │    Private Subnet (AZ-c)    │ │
│  │     172.32.2.0/24            │      172.32.3.0/24          │ │
│  │           │                              │                 │ │
│  │           └──────────────────────────────┘                 │ │
│  │                 (NAT経由で外部通信)                          │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

## CI/CD

GitHub Actionsによる自動化パイプラインを導入しています。

| ワークフロー | トリガー | 処理内容 |
|-------------|---------|---------|
| `terraform-plan.yml` | PRを作成（mainブランチ向け） | `fmt -check` → `validate` → `plan` を実行し、結果をPRコメントに投稿 |
| `terraform-apply.yml` | mainブランチへのマージ | `terraform apply -auto-approve` を実行 |

### フロー

```
PR作成 → fmt check → validate → plan → PRコメントに結果投稿
                                          ↓ レビュー & マージ
                                    apply -auto-approve
```

### 前提条件（AWS側の手動セットアップ）

CI/CDを利用するには、以下のAWSリソースを事前に作成する必要があります。

1. **IAM OIDC Identity Provider**: `token.actions.githubusercontent.com` を登録
2. **IAM Role**: GitHub Actionsが引き受けるロール（Terraform実行に必要な権限を付与）
3. **GitHub Secrets**: リポジトリに `AWS_ROLE_ARN` シークレットとしてIAMロールのARNを設定

## 前提条件

- Terraform >= 1.5.0
- AWS CLI（認証設定済み、ローカル実行時）
- AWS Provider ~> 5.0

## 使い方

### ローカル実行

```bash
terraform init
terraform plan
terraform apply
```

### CI/CD経由（推奨）

1. featureブランチで変更をコミット
2. mainブランチ向けにPRを作成 → `terraform plan` 結果がPRコメントに投稿される
3. レビュー後にマージ → `terraform apply` が自動実行される

## 変数一覧

| 変数名 | 説明 | デフォルト値 |
|--------|------|-------------|
| `aws_region` | AWSリージョン | `ap-northeast-1` |
| `environment` | 環境名 | `dev` |
| `vpc_name` | VPC名（SSMパラメータパスに使用） | `shared` |
| `vpc_cidr` | VPCのCIDRブロック | `10.0.0.0/16` |

## 出力一覧

| 出力名 | 説明 |
|--------|------|
| `vpc_id` | VPC ID |
| `public_subnet_ids` | パブリックサブネットIDのリスト |
| `private_subnet_ids` | プライベートサブネットIDのリスト |
| `vpc_ssm_prefix` | SSMパラメータのプレフィックス |
| `ssm_vpc_id_param` | VPC IDのSSMパラメータ名 |
| `ssm_private_subnets_param` | プライベートサブネットのSSMパラメータ名 |
| `ssm_public_subnets_param` | パブリックサブネットのSSMパラメータ名 |

## 他プロジェクトからの利用方法

このVPCを他のTerraformプロジェクトから参照する場合、SSM Parameter Storeを使用します。

### SSMパラメータ構造

```
/{vpc_name}/{environment}/vpc/
├── vpc-id           # VPC ID（文字列）
├── private-subnets  # プライベートサブネット（JSON）
└── public-subnets   # パブリックサブネット（JSON）
```

### 参照例（Terraform）

```hcl
# VPC IDの取得
data "aws_ssm_parameter" "vpc_id" {
  name = "/shared/dev/vpc/vpc-id"
}

# プライベートサブネットの取得
data "aws_ssm_parameter" "private_subnets" {
  name = "/shared/dev/vpc/private-subnets"
}

locals {
  vpc_id = data.aws_ssm_parameter.vpc_id.value
  # JSONをデコードして使用
  private_subnets = jsondecode(data.aws_ssm_parameter.private_subnets.value)
}

# 使用例: Lambda関数をVPC内に配置
resource "aws_lambda_function" "example" {
  # ...省略...
  vpc_config {
    subnet_ids         = values(local.private_subnets)
    security_group_ids = [aws_security_group.example.id]
  }
}
```

## ディレクトリ構造

```
.
├── .github/
│   └── workflows/
│       ├── terraform-plan.yml   # PR時のvalidate & plan
│       └── terraform-apply.yml  # マージ時のapply
├── main.tf              # VPCモジュールの呼び出し
├── variables.tf         # ルートモジュールの変数定義
├── versions.tf          # Terraformとプロバイダーのバージョン指定
├── terraform.tfvars     # 変数の実際の値
└── modules/
    └── vpc/
        ├── main.tf      # VPC、サブネット、NAT Gateway、SSMパラメータ
        ├── variables.tf # モジュールの変数定義
        └── outputs.tf   # モジュールの出力定義
```

## 注意事項

### NAT Gateway単一構成

コスト最適化のため、NAT Gatewayは単一（最初のパブリックサブネットのみ）で構成されています。

- **メリット**: コスト削減
- **デメリット**: NAT Gateway障害時に全プライベートサブネットの外部通信が影響を受ける

本番環境で高可用性が必要な場合は、各AZにNAT Gatewayを配置するよう変更を検討してください。

### デフォルトタグ

すべてのリソースに以下のタグが自動付与されます：

- `Environment`: 環境名
- `ManagedBy`: Terraform
