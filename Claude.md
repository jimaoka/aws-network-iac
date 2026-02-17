# Claude.md - AIアシスタント向けガイド

## レポジトリの目的

このレポジトリは、複数プロジェクトで共有するAWS VPCインフラを管理します。VPC、サブネット、NAT Gateway、ルートテーブル、RDS DBサブネットグループを作成し、SSM Parameter Storeを通じて他プロジェクトがこれらのリソースを参照できるようにします。

## ディレクトリ構造と各ファイルの役割

```
.
├── .github/
│   └── workflows/
│       ├── terraform-plan.yml   # PR時: fmt check → validate → plan → PRコメント投稿
│       └── terraform-apply.yml  # mainマージ時: apply -auto-approve
├── main.tf              # エントリーポイント。VPCモジュールを呼び出す
├── variables.tf         # ルートモジュールの変数定義（region, environment, vpc_name, vpc_cidr）
├── versions.tf          # Terraform/プロバイダーバージョン、プロバイダー設定
├── terraform.tfvars     # 実際の変数値（172.32.0.0/16, ap-northeast-1, dev）
└── modules/
    └── vpc/
        ├── main.tf      # 実際のリソース定義（VPC、サブネット、IGW、NAT、ルートテーブル、DBサブネットグループ、SSMパラメータ）
        ├── variables.tf # モジュール入力変数
        └── outputs.tf   # モジュール出力（VPC ID、サブネットID、DBサブネットグループ名、SSMパラメータ名）
```

## 主要なリソースと設計方針

### ネットワーク構成

1. **VPC**: 単一VPC（デフォルト172.32.0.0/16）
2. **サブネット**: 2つのAZ（ap-northeast-1a, ap-northeast-1c）にpublic/private各1つずつ
3. **NAT Gateway**: コスト最適化のため単一構成（最初のパブリックサブネットに配置）
4. **ルートテーブル**: public（IGW経由）とprivate（NAT経由）の2つ

### SSMパラメータによる共有

SSMパラメータのパス構造: `/{vpc_name}/{environment}/vpc/`

| パラメータ | 値 |
|-----------|-----|
| `vpc-id` | VPC ID（文字列） |
| `private-subnets` | `{"ap-northeast-1a": "subnet-xxx", "ap-northeast-1c": "subnet-yyy"}` |
| `public-subnets` | 同上形式 |
| `rds-db-subnet-group-name` | DBサブネットグループ名（文字列） |

### サブネットCIDR計算

`cidrsubnet(vpc_cidr, 8, index)` を使用:
- Public: index 0, 1 → /24サブネット
- Private: index 2, 3 → /24サブネット

## CI/CD パイプライン

GitHub Actionsで `terraform plan` → `apply` を自動実行する。

### ワークフロー

- **`terraform-plan.yml`**: PR作成時に `fmt -check` → `validate` → `plan` を実行。plan結果をPRコメントに投稿（既存コメントがあれば更新）。
- **`terraform-apply.yml`**: mainマージ時に `apply -auto-approve` を実行。`concurrency` で同時実行を防止。

### AWS認証

OIDC認証を使用。GitHub Secretsの `AWS_ROLE_ARN` にIAMロールARNを設定する必要がある。

### ワークフロー変更時の注意点

- Terraformバージョン指定（`~> 1.5`）は `versions.tf` の `required_version` と整合させること
- AWSリージョン（`ap-northeast-1`）はワークフロー内にハードコードされている
- `.terraform.lock.hcl` はgit管理対象。CIで一貫したプロバイダーバージョンを保証するため

## 変更時の注意点

### VPC CIDRの変更

CIDRの変更はVPCの再作成が必要。既存リソースがある場合は影響が大きい。

### AZ数の変更

`locals.azs` で最初の2つのAZを使用。変更する場合は `slice()` の第3引数を修正。

### NAT Gatewayの高可用性化

現在は単一NAT Gateway。HA化する場合:
1. `aws_eip.nat` と `aws_nat_gateway.main` を `count = length(local.azs)` に変更
2. `aws_route_table.private` を各AZごとに作成

### SSMパラメータ名の変更

他プロジェクトが参照している可能性があるため、パラメータ名の変更は慎重に。

## よくある操作パターン

### 新しい環境の追加

```bash
# terraform.tfvarsを編集して環境名を変更
# または -var オプションで上書き
terraform apply -var="environment=prod"
```

### 他プロジェクトでのVPC参照方法

```hcl
data "aws_ssm_parameter" "vpc_id" {
  name = "/shared/dev/vpc/vpc-id"
}

data "aws_ssm_parameter" "private_subnets" {
  name = "/shared/dev/vpc/private-subnets"
}

locals {
  private_subnet_ids = values(jsondecode(data.aws_ssm_parameter.private_subnets.value))
}

data "aws_ssm_parameter" "db_subnet_group" {
  name = "/shared/dev/vpc/rds-db-subnet-group-name"
}
```

### 現在の状態確認

```bash
terraform show
terraform output
```

### リソースの依存関係確認

```bash
terraform graph | dot -Tpng > graph.png
```
