#!/usr/bin/env python3
"""
CropAI Phase 2 - Backend Integration Tests
Tests the complete user journey via API endpoints
"""

import requests
import json
import time
from typing import Dict, Any, Tuple
from datetime import datetime

# Configuration
API_BASE_URL = "http://localhost:8000"
import uuid
_unique_id = str(uuid.uuid4())[:8]
TEST_USER_EMAIL = f"integration_test_{_unique_id}@example.com"
TEST_USER_PASSWORD = "IntegrationPass123!"
TEST_USER_NAME = "Integration Tester"

# Global state
test_results = {
    "passed": 0,
    "failed": 0,
    "tests": [],
    "timings": {}
}

# Test data storage
user_data = {}
farm_data = {}
diagnosis_data = {}
alert_data = {}


def print_header(text: str):
    """Print a formatted header"""
    print(f"\n{'='*70}")
    print(f"  {text}")
    print(f"{'='*70}\n")


def print_test(test_name: str):
    """Print a test name"""
    print(f"→ {test_name}...", end=" ", flush=True)


def print_pass():
    """Print pass indicator"""
    print("✅ PASS")


def print_fail(error: str = ""):
    """Print fail indicator with optional error"""
    print(f"❌ FAIL")
    if error:
        print(f"  Error: {error}")


def record_test(test_name: str, passed: bool, timing: float = 0, error: str = ""):
    """Record test result"""
    test_results["tests"].append({
        "name": test_name,
        "passed": passed,
        "timing": timing,
        "error": error
    })
    if passed:
        test_results["passed"] += 1
    else:
        test_results["failed"] += 1
    
    if timing > 0:
        test_results["timings"][test_name] = timing


def healthz_check() -> bool:
    """TC-Health: Verify backend is running"""
    print_test("Backend Health Check")
    start = time.time()
    
    try:
        resp = requests.get(f"{API_BASE_URL}/healthz", timeout=5)
        timing = (time.time() - start) * 1000
        
        if resp.status_code == 200 and resp.json().get("status") == "ok":
            print_pass()
            record_test("Backend Health Check", True, timing)
            return True
        else:
            print_fail(f"Status: {resp.status_code}")
            record_test("Backend Health Check", False, timing, f"Status: {resp.status_code}")
            return False
    except Exception as e:
        timing = (time.time() - start) * 1000
        print_fail(str(e))
        record_test("Backend Health Check", False, timing, str(e))
        return False


def tc1_registration() -> bool:
    """TC1: User Registration & Login"""
    print_test("TC1: User Registration")
    start = time.time()
    
    try:
        payload = {
            "email": TEST_USER_EMAIL,
            "password": TEST_USER_PASSWORD,
            "display_name": TEST_USER_NAME
        }
        
        resp = requests.post(
            f"{API_BASE_URL}/api/v1/auth/register",
            json=payload,
            timeout=5
        )
        timing = (time.time() - start) * 1000
        
        if resp.status_code in [200, 201]:
            data = resp.json()
            user_data["id"] = data.get("user_id")
            user_data["token"] = data.get("access_token")
            user_data["email"] = data.get("email")
            
            print_pass()
            record_test("TC1: User Registration", True, timing)
            print(f"  → User ID: {user_data.get('id')}")
            print(f"  → Response time: {timing:.1f}ms")
            return True
        else:
            error_detail = resp.text[:200] if resp.text else f"Status: {resp.status_code}"
            print_fail(f"Status: {resp.status_code}")
            record_test("TC1: User Registration", False, timing, error_detail)
            return False
            
    except Exception as e:
        timing = (time.time() - start) * 1000
        print_fail(str(e))
        record_test("TC1: User Registration", False, timing, str(e))
        return False


def tc1_login() -> bool:
    """TC1: Login after registration"""
    print_test("TC1: User Login")
    start = time.time()
    
    try:
        payload = {
            "email": TEST_USER_EMAIL,
            "password": TEST_USER_PASSWORD
        }
        
        resp = requests.post(
            f"{API_BASE_URL}/api/v1/auth/login",
            json=payload,
            timeout=5
        )
        timing = (time.time() - start) * 1000
        
        if resp.status_code in [200, 201]:
            data = resp.json()
            if "access_token" not in data:
                print_fail("No access_token in response")
                record_test("TC1: User Login", False, timing, "No token in response")
                return False
            
            user_data["token"] = data.get("access_token")
            print_pass()
            record_test("TC1: User Login", True, timing)
            print(f"  → Response time: {timing:.1f}ms")
            return True
        else:
            error_detail = resp.text[:200] if resp.text else f"Status: {resp.status_code}"
            print_fail(f"Status: {resp.status_code}")
            record_test("TC1: User Login", False, timing, error_detail)
            return False
            
    except Exception as e:
        timing = (time.time() - start) * 1000
        print_fail(str(e))
        record_test("TC1: User Login", False, timing, str(e))
        return False


def tc2_farm_setup() -> bool:
    """TC2: Create a farm"""
    print_test("TC2: Farm Setup")
    start = time.time()
    
    if not user_data.get("token"):
        print_fail("No auth token available")
        record_test("TC2: Farm Setup", False, 0, "No auth token")
        return False
    
    try:
        headers = {"Authorization": f"Bearer {user_data['token']}"}
        payload = {
            "name": "Integration Test Farm",
            "latitude": 31.3203,
            "longitude": 75.4249,
            "timezone": "Asia/Kolkata",
            "default_crop_code": "tomato"
        }
        
        resp = requests.post(
            f"{API_BASE_URL}/api/v1/farms",
            json=payload,
            headers=headers,
            timeout=5
        )
        timing = (time.time() - start) * 1000
        
        if resp.status_code in [200, 201]:
            data = resp.json()
            farm_data["id"] = data.get("id")
            farm_data["name"] = data.get("name")
            
            print_pass()
            record_test("TC2: Farm Setup", True, timing)
            print(f"  → Farm ID: {farm_data.get('id')}")
            print(f"  → Response time: {timing:.1f}ms")
            return True
        else:
            error_detail = resp.text[:200] if resp.text else f"Status: {resp.status_code}"
            print_fail(f"Status: {resp.status_code}")
            record_test("TC2: Farm Setup", False, timing, error_detail)
            return False
            
    except Exception as e:
        timing = (time.time() - start) * 1000
        print_fail(str(e))
        record_test("TC2: Farm Setup", False, timing, str(e))
        return False


def tc4_weather_check() -> bool:
    """TC4: Get weather for farm"""
    print_test("TC4: Weather & Risk")
    start = time.time()
    
    if not user_data.get("token") or not farm_data.get("id"):
        print_fail("Missing token or farm ID")
        record_test("TC4: Weather & Risk", False, 0, "Missing prerequisites")
        return False
    
    try:
        headers = {"Authorization": f"Bearer {user_data['token']}"}
        
        resp = requests.get(
            f"{API_BASE_URL}/api/v1/weather/current",
            params={
                "latitude": 31.3203,
                "longitude": 75.4249
            },
            headers=headers,
            timeout=5
        )
        timing = (time.time() - start) * 1000
        
        if resp.status_code == 200:
            data = resp.json()
            temp = data.get("temperature_c")
            humidity = data.get("relative_humidity")
            
            print_pass()
            record_test("TC4: Weather & Risk", True, timing)
            print(f"  → Temperature: {temp}°C")
            print(f"  → Humidity: {humidity}%")
            print(f"  → Response time: {timing:.1f}ms")
            return True
        else:
            error_detail = resp.text[:200] if resp.text else f"Status: {resp.status_code}"
            print_fail(f"Status: {resp.status_code}")
            record_test("TC4: Weather & Risk", False, timing, error_detail)
            return False
            
    except Exception as e:
        timing = (time.time() - start) * 1000
        print_fail(str(e))
        record_test("TC4: Weather & Risk", False, timing, str(e))
        return False


def tc6_alerts() -> bool:
    """TC6: Get alerts"""
    print_test("TC6: Alerts")
    start = time.time()
    
    if not user_data.get("token"):
        print_fail("No auth token available")
        record_test("TC6: Alerts", False, 0, "No auth token")
        return False
    
    try:
        headers = {"Authorization": f"Bearer {user_data['token']}"}
        
        resp = requests.get(
            f"{API_BASE_URL}/api/v1/alerts",
            headers=headers,
            timeout=5
        )
        timing = (time.time() - start) * 1000
        
        if resp.status_code == 200:
            data = resp.json()
            alerts_list = data if isinstance(data, list) else data.get("alerts", [])
            
            print_pass()
            record_test("TC6: Alerts", True, timing)
            print(f"  → Alerts found: {len(alerts_list)}")
            print(f"  → Response time: {timing:.1f}ms")
            return True
        else:
            error_detail = resp.text[:200] if resp.text else f"Status: {resp.status_code}"
            print_fail(f"Status: {resp.status_code}")
            record_test("TC6: Alerts", False, timing, error_detail)
            return False
            
    except Exception as e:
        timing = (time.time() - start) * 1000
        print_fail(str(e))
        record_test("TC6: Alerts", False, timing, str(e))
        return False


def api_coverage_check() -> bool:
    """Check if all required API endpoints exist"""
    print_test("API Endpoint Coverage Check")
    
    endpoints_to_check = [
        ("GET", "/docs"),
        ("GET", "/healthz"),
        ("POST", "/auth/register"),
        ("POST", "/auth/login"),
        ("GET", "/farms"),
        ("POST", "/farms"),
        ("GET", "/weather/current"),
        ("POST", "/risk/predict"),
        ("GET", "/alerts"),
    ]
    
    headers = {"Authorization": f"Bearer dummy-token"} if user_data.get("token") else {}
    missing = []
    
    for method, endpoint in endpoints_to_check:
        try:
            if method == "GET":
                resp = requests.get(f"{API_BASE_URL}{endpoint}", headers=headers, timeout=2)
            else:
                resp = requests.post(f"{API_BASE_URL}{endpoint}", json={}, headers=headers, timeout=2)
            
            # 404 means endpoint missing, any other response means it exists
            if resp.status_code == 404:
                missing.append(endpoint)
        except:
            pass
    
    if not missing:
        print_pass()
        record_test("API Endpoint Coverage", True)
        return True
    else:
        print_fail(f"Missing endpoints: {missing}")
        record_test("API Endpoint Coverage", False, error=f"Missing: {missing}")
        return False


def print_summary():
    """Print test summary"""
    print_header("TEST SUMMARY")
    
    total = test_results["passed"] + test_results["failed"]
    pass_rate = (test_results["passed"] / total * 100) if total > 0 else 0
    
    print(f"Total Tests: {total}")
    print(f"Passed: {test_results['passed']} ✅")
    print(f"Failed: {test_results['failed']} ❌")
    print(f"Pass Rate: {pass_rate:.1f}%\n")
    
    if test_results["timings"]:
        print("Performance Metrics:")
        for test_name, timing in sorted(test_results["timings"].items()):
            status = "✅" if timing < 1000 else "⚠️" if timing < 5000 else "❌"
            print(f"  {status} {test_name}: {timing:.1f}ms")
    
    print("\nDetailed Results:")
    for test in test_results["tests"]:
        status = "✅" if test["passed"] else "❌"
        timing_str = f" ({test['timing']:.1f}ms)" if test["timing"] > 0 else ""
        print(f"  {status} {test['name']}{timing_str}")
        if test["error"]:
            print(f"     Error: {test['error']}")


def main():
    """Run all integration tests"""
    print_header("CropAI Phase 2 - Backend Integration Tests")
    print(f"API Base URL: {API_BASE_URL}")
    print(f"Start Time: {datetime.now().isoformat()}\n")
    
    # Pre-flight checks
    if not healthz_check():
        print_header("❌ BACKEND NOT RUNNING")
        print("Please start the backend with:")
        print("  cd /home/kratos/Documents/cropAI/backend")
        print("  python3 -c \"import os; os.environ['DATABASE_URL']='sqlite:///./cropcare_dev.db'; ...")
        return
    
    # API coverage
    api_coverage_check()
    
    # Test Cases
    print_header("Critical Test Cases")
    
    tc1_registration()
    tc1_login()
    tc2_farm_setup()
    tc4_weather_check()
    tc6_alerts()
    
    # Summary
    print_summary()
    
    print_header("Test Execution Complete")
    print(f"End Time: {datetime.now().isoformat()}\n")
    
    # Exit code
    if test_results["failed"] > 0:
        print("⚠️  Some tests failed. See details above.\n")
        exit(1)
    else:
        print("✅ All tests passed!\n")
        exit(0)


if __name__ == "__main__":
    main()
