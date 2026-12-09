from datetime import date, timedelta


def auth():
    return {"X-API-Key": "test-key"}


def test_roadmap_progress_checkin_and_today_target(client):
    goal = client.post("/api/v1/goals", headers=auth(), json={"title": "Learn DSA", "period": "monthly"}).json()
    roadmap = client.post("/api/v1/roadmaps", headers=auth(), json={"goal_id": goal["id"], "title": "DSA", "pace_type": "manual"}).json()
    today = date.today().isoformat()
    item = client.post(f"/api/v1/roadmaps/{roadmap['id']}/items", headers=auth(), json={"title": "Arrays", "planned_date": today}).json()
    status = client.get(f"/api/v1/roadmaps/{roadmap['id']}", headers=auth()).json()["status"]
    assert status["status"] == "BEHIND"
    today_data = client.get("/api/v1/progress/today", headers=auth()).json()
    assert today_data["primary_next_action"]["id"] == item["id"]
    saved = client.post("/api/v1/check-ins", headers=auth(), json={"roadmap_item_id": item["id"], "date": today, "result": "complete", "progress_percent": 100})
    assert saved.status_code == 200
    status = client.get(f"/api/v1/roadmaps/{roadmap['id']}", headers=auth()).json()["status"]
    assert status["status"] == "COMPLETED"
    assert status["progress_percent"] == 100


def test_roadmap_overdue_is_deterministic(client):
    goal = client.post("/api/v1/goals", headers=auth(), json={"title": "Finish", "period": "weekly"}).json()
    old = (date.today() - timedelta(days=1)).isoformat()
    roadmap = client.post("/api/v1/roadmaps", headers=auth(), json={"goal_id": goal["id"], "title": "Finish plan", "target_date": old}).json()
    client.post(f"/api/v1/roadmaps/{roadmap['id']}/items", headers=auth(), json={"title": "Work"})
    status = client.get(f"/api/v1/roadmaps/{roadmap['id']}", headers=auth()).json()["status"]
    assert status["status"] == "OVERDUE"


def test_recovery_requires_explicit_choice_and_records_result(client):
    goal = client.post("/api/v1/goals", headers=auth(), json={"title": "Recover", "period": "weekly"}).json()
    roadmap = client.post("/api/v1/roadmaps", headers=auth(), json={"goal_id": goal["id"], "title": "Plan"}).json()
    first = client.post(f"/api/v1/roadmaps/{roadmap['id']}/items", headers=auth(), json={"title": "A"}).json()
    second = client.post(f"/api/v1/roadmaps/{roadmap['id']}/items", headers=auth(), json={"title": "B"}).json()
    moved = client.post(f"/api/v1/roadmaps/{roadmap['id']}/recovery", headers=auth(), json={"action": "move_unfinished", "target_date": "2030-01-01"})
    assert moved.status_code == 200
    details = client.get(f"/api/v1/roadmaps/{roadmap['id']}", headers=auth()).json()
    assert {item["planned_date"] for item in details["items"]} == {"2030-01-01", "2030-01-02"}
    split = client.post(f"/api/v1/roadmaps/{roadmap['id']}/recovery", headers=auth(), json={"action": "split_item", "item_id": first["id"], "split_titles": ["A1", "A2"]})
    assert split.status_code == 200
    assert client.post(f"/api/v1/roadmaps/{roadmap['id']}/recovery", headers=auth(), json={"action": "pause"}).json()["status"]["status"] == "PAUSED"


def test_next_action_prefers_overdue_high_priority_task(client):
    due = (date.today() - timedelta(days=1)).isoformat() + "T09:00:00+00:00"
    client.post("/api/v1/tasks", headers=auth(), json={"title": "Urgent", "priority": "high", "due_at": due})
    result = client.get("/api/v1/progress/today", headers=auth()).json()
    assert result["primary_next_action"]["title"] == "Urgent"
