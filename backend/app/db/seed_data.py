"""Seed data for disease classes and recommendations."""

from app.db.models import DiseaseClass, Recommendation

# Disease classes seed data
DISEASE_CLASSES_SEED = [
    {
        "class_name": "Early_Blight",
        "disease_name": "Early Blight",
        "crop_type": "tomato",
        "description": "Fungal disease (Alternaria solani) causing brown lesions on leaves",
        "symptoms": "Dark brown lesions with concentric rings on leaves; spreads in wet conditions",
        "prevention_tips": [
            "Plant resistant varieties",
            "Avoid overhead watering",
            "Increase air circulation",
            "Remove infected leaves promptly",
            "Avoid working in wet field",
        ],
    },
    {
        "class_name": "Late_Blight",
        "disease_name": "Late Blight",
        "crop_type": "tomato",
        "description": "Fungal disease (Phytophthora infestans) causing water-soaked lesions",
        "symptoms": "Water-soaked spots on leaves and stems; white mold on leaf undersides",
        "prevention_tips": [
            "Plant resistant varieties",
            "Remove infected plants immediately",
            "Avoid overhead watering",
            "Ensure good air circulation",
            "Monitor forecast for cool, wet conditions",
        ],
    },
    {
        "class_name": "Leaf_Spot",
        "disease_name": "Leaf Spot",
        "crop_type": "tomato",
        "description": "Various fungal leaf spot diseases",
        "symptoms": "Circular spots with concentric rings on leaves",
        "prevention_tips": [
            "Remove affected leaves",
            "Improve air circulation",
            "Avoid overhead watering",
            "Sanitize tools and hands",
            "Rotate crops yearly",
        ],
    },
    {
        "class_name": "Powdery_Mildew",
        "disease_name": "Powdery Mildew",
        "crop_type": "tomato",
        "description": "Fungal disease creating white powder on leaves",
        "symptoms": "White powdery coating on leaf surfaces",
        "prevention_tips": [
            "Improve air circulation",
            "Reduce humidity",
            "Remove affected leaves",
            "Space plants appropriately",
            "Water at soil level",
        ],
    },
    {
        "class_name": "Septoria_Leaf_Spot",
        "disease_name": "Septoria Leaf Spot",
        "crop_type": "tomato",
        "description": "Fungal disease (Septoria lycopersici)",
        "symptoms": "Small circular spots with dark margins and gray centers",
        "prevention_tips": [
            "Remove infected leaves early",
            "Avoid overhead watering",
            "Improve air circulation",
            "Rotate crops",
            "Use resistant varieties",
        ],
    },
    {
        "class_name": "Yellow_Leaf_Curl",
        "disease_name": "Yellow Leaf Curl",
        "crop_type": "tomato",
        "description": "Viral disease spread by whiteflies",
        "symptoms": "Yellowing and curling of leaves; plant stunting",
        "prevention_tips": [
            "Control whitefly population",
            "Remove infected plants",
            "Plant resistant varieties",
            "Use reflective mulches",
            "Monitor for infected plants",
        ],
    },
    {
        "class_name": "Healthy",
        "disease_name": "Healthy Leaf",
        "crop_type": "tomato",
        "description": "No disease detected",
        "symptoms": "Normal leaf appearance",
        "prevention_tips": [
            "Continue regular monitoring",
            "Maintain good farm hygiene",
            "Follow crop rotation practices",
        ],
    },
]

# Recommendations seed data
RECOMMENDATIONS_SEED = [
    # Early Blight recommendations
    {
        "disease_name": "Early_Blight",
        "severity": "low",
        "recommendations": [
            {"text": "Monitor leaves weekly for symptoms", "action_type": "monitor", "order": 1},
            {"text": "Maintain good air circulation", "action_type": "space", "order": 2},
            {"text": "Avoid overhead watering", "action_type": "water", "order": 3},
        ],
    },
    {
        "disease_name": "Early_Blight",
        "severity": "moderate",
        "recommendations": [
            {"text": "Remove affected leaves", "action_type": "prune", "order": 1},
            {"text": "Increase spacing between plants", "action_type": "space", "order": 2},
            {"text": "Switch to drip irrigation", "action_type": "water", "order": 3},
            {"text": "Remove lower leaves to improve air flow", "action_type": "prune", "order": 4},
        ],
    },
    {
        "disease_name": "Early_Blight",
        "severity": "high",
        "recommendations": [
            {"text": "Remove severely affected leaves and stems immediately", "action_type": "prune", "order": 1},
            {"text": "Implement intensive management practices", "action_type": "manage", "order": 2},
            {"text": "Increase air circulation (remove more foliage if necessary)", "action_type": "space", "order": 3},
            {"text": "Consider consulting an agricultural expert", "action_type": "expert", "order": 4},
        ],
    },
    # Late Blight recommendations
    {
        "disease_name": "Late_Blight",
        "severity": "low",
        "recommendations": [
            {"text": "Monitor for cool, wet conditions", "action_type": "monitor", "order": 1},
            {"text": "Ensure good air circulation", "action_type": "space", "order": 2},
        ],
    },
    {
        "disease_name": "Late_Blight",
        "severity": "moderate",
        "recommendations": [
            {"text": "Remove infected plants immediately", "action_type": "prune", "order": 1},
            {"text": "Avoid overhead watering", "action_type": "water", "order": 2},
            {"text": "Improve air circulation", "action_type": "space", "order": 3},
        ],
    },
    {
        "disease_name": "Late_Blight",
        "severity": "high",
        "recommendations": [
            {"text": "Remove all infected plants", "action_type": "prune", "order": 1},
            {"text": "Isolate from other tomato fields", "action_type": "manage", "order": 2},
            {"text": "Consult agricultural expert immediately", "action_type": "expert", "order": 3},
        ],
    },
]


def get_disease_classes_models():
    """Convert seed data to ORM models."""
    models = []
    for dc in DISEASE_CLASSES_SEED:
        model = DiseaseClass(
            class_name=dc["class_name"],
            disease_name=dc["disease_name"],
            crop_type=dc["crop_type"],
            description=dc["description"],
            symptoms=dc["symptoms"],
            prevention_tips=dc["prevention_tips"],
        )
        models.append(model)
    return models


def get_recommendations_models():
    """Convert seed data to ORM models (requires disease_class_id mapping)."""
    # This will be called after disease classes are created with their IDs
    return RECOMMENDATIONS_SEED
