"""Add disease_classes, recommendations, scans, and auth_tokens tables

Revision ID: 0002_add_disease_scans
Revises: 0001_initial
Create Date: 2026-11-27
"""
import sqlalchemy as sa
from alembic import op

revision = "0002_add_disease_scans"
down_revision = "0001_initial"
branch_labels = None
depends_on = None

TS = sa.DateTime(timezone=True)


def upgrade() -> None:
    """Create new tables: disease_classes, recommendations, scans, auth_tokens."""
    
    # Create disease_classes table
    op.create_table(
        "disease_classes",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("class_name", sa.String(50), nullable=False),
        sa.Column("disease_name", sa.String(100), nullable=False),
        sa.Column("crop_type", sa.String(50), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("symptoms", sa.Text(), nullable=True),
        sa.Column("prevention_tips", sa.JSON(), nullable=False),
        sa.Column("created_at", TS, nullable=False),
        sa.UniqueConstraint("class_name", "crop_type", name="uq_disease_class_crop"),
    )

    # Create recommendations table
    op.create_table(
        "recommendations",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("disease_class_id", sa.Integer(), sa.ForeignKey("disease_classes.id", ondelete="CASCADE"), nullable=False),
        sa.Column("severity", sa.String(20), nullable=False),
        sa.Column("recommendation_text", sa.Text(), nullable=False),
        sa.Column("action_type", sa.String(50), nullable=True),
        sa.Column("ordering", sa.Integer(), nullable=False),
        sa.Column("created_at", TS, nullable=False),
    )

    # Create scans table
    op.create_table(
        "scans",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("scan_uuid", sa.Uuid(), nullable=False),
        sa.Column("disease_class", sa.String(50), nullable=False),
        sa.Column("disease_name", sa.String(100), nullable=False),
        sa.Column("confidence", sa.Float(), nullable=False),
        sa.Column("calibrated_confidence", sa.Float(), nullable=False),
        sa.Column("severity", sa.String(20), nullable=False),
        sa.Column("recommendations", sa.JSON(), nullable=False),
        sa.Column("model_version", sa.String(20), nullable=False),
        sa.Column("inference_time_ms", sa.Integer(), nullable=True),
        sa.Column("image_url", sa.String(500), nullable=True),
        sa.Column("image_hash", sa.String(64), nullable=True),
        sa.Column("scan_metadata", sa.JSON(), nullable=False),
        sa.Column("created_at", TS, nullable=False),
        sa.Column("synced_at", TS, nullable=True),
        sa.UniqueConstraint("scan_uuid", name="uq_scans_scan_uuid"),
    )
    op.create_index("ix_scans_user_created", "scans", ["user_id", "created_at"])

    # Create auth_tokens table
    op.create_table(
        "auth_tokens",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("access_token", sa.String(500), nullable=False),
        sa.Column("refresh_token", sa.String(500), nullable=True),
        sa.Column("expires_at", TS, nullable=False),
        sa.Column("created_at", TS, nullable=False),
        sa.UniqueConstraint("access_token", name="uq_auth_tokens_access"),
    )
    op.create_index("ix_auth_tokens_user_id", "auth_tokens", ["user_id"])


def downgrade() -> None:
    """Drop new tables."""
    op.drop_table("auth_tokens")
    op.drop_table("scans")
    op.drop_table("recommendations")
    op.drop_table("disease_classes")
