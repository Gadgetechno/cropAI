"""Database initialization script to seed default data."""

from sqlalchemy.orm import Session
from app.db.models import DiseaseClass, Recommendation
from app.db.seed_data import DISEASE_CLASSES_SEED, RECOMMENDATIONS_SEED


def init_disease_classes(db: Session) -> None:
    """Initialize disease classes and recommendations in database."""
    
    # Check if already seeded
    existing = db.query(DiseaseClass).first()
    if existing:
        print("✓ Disease classes already seeded, skipping...")
        return
    
    print("Seeding disease classes...")
    
    # Create disease classes
    disease_classes_map = {}
    for dc_data in DISEASE_CLASSES_SEED:
        dc = DiseaseClass(
            class_name=dc_data["class_name"],
            disease_name=dc_data["disease_name"],
            crop_type=dc_data["crop_type"],
            description=dc_data["description"],
            symptoms=dc_data["symptoms"],
            prevention_tips=dc_data["prevention_tips"],
        )
        db.add(dc)
        db.flush()  # Get the ID
        disease_classes_map[dc_data["class_name"]] = dc.id
        print(f"  ✓ Created disease class: {dc_data['disease_name']} ({dc_data['class_name']})")
    
    db.commit()
    
    print("Seeding recommendations...")
    
    # Create recommendations
    for rec_data in RECOMMENDATIONS_SEED:
        disease_class_id = disease_classes_map.get(rec_data["disease_name"])
        if not disease_class_id:
            print(f"  ⚠ Warning: Disease class not found for {rec_data['disease_name']}")
            continue
        
        for idx, rec in enumerate(rec_data["recommendations"]):
            recommendation = Recommendation(
                disease_class_id=disease_class_id,
                severity=rec_data["severity"],
                recommendation_text=rec["text"],
                action_type=rec["action_type"],
                ordering=rec["order"],
            )
            db.add(recommendation)
        
        db.commit()
        print(f"  ✓ Created {len(rec_data['recommendations'])} recommendations for {rec_data['disease_name']} ({rec_data['severity']})")
    
    print("✓ Database initialization complete!")


if __name__ == "__main__":
    from app.db.session import SessionLocal
    
    db = SessionLocal()
    try:
        init_disease_classes(db)
    finally:
        db.close()
