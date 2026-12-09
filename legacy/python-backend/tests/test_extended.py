from datetime import datetime, timezone, date
def auth(): return {"X-API-Key": "test-key"}

def test_routine_materialization_and_search(client):
    r = client.post('/api/v1/routines', headers=auth(), json={'name':'Morning Study','cadence':'weekdays','start_time':'08:00','duration_minutes':60,'category':'study'})
    assert r.status_code == 200
    rid = r.json()['id']
    r = client.get(f'/api/v1/routines/{rid}/occurrences/2026-09-28', headers=auth())
    assert r.json()['occurs'] is True
    r = client.post(f'/api/v1/routines/{rid}/materialize/2026-09-28', headers=auth())
    assert r.status_code == 200
    r = client.get('/api/v1/search?q=Morning', headers=auth())
    assert any(x['type'] == 'event' for x in r.json())

def test_habit_streak(client):
    h = client.post('/api/v1/habits', headers=auth(), json={'name':'Read'}).json()
    hid = h['id']
    for d in ['2026-09-26T08:00:00+00:00','2026-09-25T08:00:00+00:00','2026-09-24T08:00:00+00:00']:
        r = client.post(f'/api/v1/habits/{hid}/logs', headers=auth(), json={'habit_id':hid,'completed_at':d})
        assert r.status_code == 200
    assert client.get(f'/api/v1/habits/{hid}/streak', headers=auth()).json()['longest_streak'] == 3

def test_export_import_and_audit(client):
    client.post('/api/v1/notes', headers=auth(), json={'title':'Backup me','body':'hello'})
    exported = client.get('/api/v1/export', headers=auth()).json()
    assert 'notes' in exported['data']
    assert 'medicine_records' not in exported['data']
    r = client.post('/api/v1/import', headers=auth(), json=exported)
    assert r.status_code == 200
    assert r.json()['skipped_existing'] >= 1
    assert client.get('/api/v1/audit', headers=auth()).status_code == 200

def test_weekly_report(client):
    client.post('/api/v1/plans', headers=auth(), json={'title':'Study','planned_start':'2026-09-21T09:00:00+00:00','planned_minutes':60})
    client.post('/api/v1/events', headers=auth(), json={'title':'Study actual','category':'study','start_at':'2026-09-21T09:00:00+00:00','duration_minutes':45})
    r = client.get('/api/v1/analytics/weekly/2026-09-21', headers=auth())
    assert r.status_code == 200
    assert r.json()['total_planned_minutes'] == 60
    assert r.json()['total_actual_minutes'] == 45

def test_sync_ack(client):
    payload = {'device_id':'phone','records':[{'record_id':'abc','operation':'upsert','version':1,'encrypted_payload':'cipher'}]}
    assert client.post('/api/v1/sync/push', headers=auth(), json=payload).status_code == 200
    r = client.post('/api/v1/sync/ack?device_id=phone', headers=auth(), json=['abc'])
    assert r.status_code == 200 and r.json()['acknowledged'] == 1
