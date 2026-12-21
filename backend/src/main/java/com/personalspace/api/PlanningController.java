package com.personalspace.api;

import com.personalspace.service.RecordService;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class PlanningController {
    private final RecordService records;
    private final JdbcTemplate jdbc;

    public PlanningController(RecordService records, JdbcTemplate jdbc) {
        this.records = records;
        this.jdbc = jdbc;
    }

    private List<Map<String, Object>> rows(String sql, Object... args) {
        var result = jdbc.queryForList(sql, args);
        for (var row : result) for (String key : Set.of("active", "enabled", "difficult", "revision_needed", "deleted")) {
            if (row.get(key) instanceof Number number) row.put(key, number.intValue() != 0);
        }
        return result;
    }

    private Map<String, Object> roadmapStatus(Map<String, Object> roadmap, List<Map<String, Object>> items) {
        LocalDate today = LocalDate.now();
        int total = 0, complete = 0, planned = 0, completedByToday = 0;
        for (var item : items) {
            if ("cancelled".equals(item.get("status"))) continue;
            total++;
            boolean done = "completed".equals(item.get("status"));
            if (done) complete++;
            String date = Objects.toString(item.get("planned_date"), "");
            if (!date.isEmpty() && date.compareTo(today.toString()) <= 0) planned++;
            String completed = Objects.toString(item.get("completion_date"), "");
            if (done && !completed.isEmpty() && completed.compareTo(today.toString()) <= 0) completedByToday++;
        }
        double actual = total == 0 ? 0 : Math.round(1000.0 * complete / total) / 10.0;
        double expected = total == 0 ? 0 : Math.round(1000.0 * planned / total) / 10.0;
        String target = Objects.toString(roadmap.get("target_date"), "");
        boolean overdue = !target.isEmpty() && target.compareTo(today.toString()) < 0 && complete < total;
        int delay = Math.max(0, planned - completedByToday);
        String state = "paused".equals(roadmap.get("status")) ? "PAUSED" :
                total == 0 ? "EMPTY" : complete == total ? "COMPLETED" :
                overdue ? "OVERDUE" : actual < expected ? "BEHIND" : "ON_TRACK";
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("roadmap_id", roadmap.get("id")); result.put("goal_id", roadmap.get("goal_id"));
        result.put("title", roadmap.get("title")); result.put("total_items", total);
        result.put("completed_items", complete); result.put("progress_percent", actual);
        result.put("expected_progress_percent", expected); result.put("planned_by_today", planned);
        result.put("completed_by_today", completedByToday); result.put("delay_items", delay);
        result.put("status", state); result.put("overdue", overdue);
        result.put("neglected", false); result.put("at_risk", false);
        return result;
    }

    @GetMapping("/roadmaps/{id}")
    public Map<String, Object> roadmap(@PathVariable String id) {
        var roadmap = records.get("roadmaps", id);
        var milestones = rows("SELECT * FROM milestones WHERE roadmap_id = ? ORDER BY order_index", id);
        var items = rows("SELECT i.* FROM roadmap_items i JOIN milestones m ON i.milestone_id=m.id WHERE m.roadmap_id=? ORDER BY m.order_index, i.order_index", id);
        return Map.of("roadmap", roadmap, "milestones", milestones, "items", items, "status", roadmapStatus(roadmap, items));
    }

    @PostMapping("/roadmaps/{id}/milestones")
    public Map<String, Object> milestone(@PathVariable String id, @RequestBody Map<String, Object> body) {
        records.get("roadmaps", id);
        var values = new HashMap<>(body);
        values.put("roadmap_id", id);
        values.putIfAbsent("order_index", jdbc.queryForObject("SELECT COALESCE(MAX(order_index),-1)+1 FROM milestones WHERE roadmap_id=?", Integer.class, id));
        return records.create("milestones", values);
    }

    @PostMapping("/roadmaps/{id}/items")
    @Transactional
    public Map<String, Object> item(@PathVariable String id, @RequestBody Map<String, Object> body) {
        records.get("roadmaps", id);
        var values = new HashMap<>(body);
        String milestoneId = Objects.toString(values.get("milestone_id"), "");
        if (milestoneId.isEmpty()) {
            var existing = rows("SELECT id FROM milestones WHERE roadmap_id=? ORDER BY order_index LIMIT 1", id);
            milestoneId = existing.isEmpty() ? milestone(id, Map.of("title", "Study plan")).get("id").toString() : existing.getFirst().get("id").toString();
        }
        var parent = records.get("milestones", milestoneId);
        if (!id.equals(parent.get("roadmap_id"))) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Milestone belongs to another roadmap");
        values.put("milestone_id", milestoneId);
        values.putIfAbsent("order_index", jdbc.queryForObject("SELECT COALESCE(MAX(order_index),-1)+1 FROM roadmap_items WHERE milestone_id=?", Integer.class, milestoneId));
        return records.create("roadmap-items", values);
    }

    @PostMapping("/roadmaps/generate")
    @Transactional
    public Map<String, Object> generate(@RequestBody Map<String, Object> body) {
        String goalId = Objects.toString(body.get("goal_id"), "");
        records.get("goals", goalId);
        LocalDate start, end;
        try {
            start = LocalDate.parse(Objects.toString(body.get("start_date"), ""));
            end = LocalDate.parse(Objects.toString(body.get("target_date"), ""));
        } catch (Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Valid start and target dates are required"); }
        if (end.isBefore(start) || ChronoUnit.DAYS.between(start, end) > 366)
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Choose a date range of up to 367 days");
        int days = Math.max(1, Math.min(7, ((Number) body.getOrDefault("study_days_per_week", 7)).intValue()));
        var topics = Arrays.stream(Objects.toString(body.get("topics"), "").split("[\n;]+"))
                .map(String::trim).map(t -> t.replaceFirst("^[-*0-9. )]+", "")).filter(t -> !t.isBlank()).toList();
        if (topics.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Topics are required");
        var roadmap = records.create("roadmaps", Map.of("goal_id", goalId, "title", Objects.toString(body.get("title"), "Study roadmap"), "start_date", start.toString(), "target_date", end.toString(), "pace_type", "generated"));
        String id = roadmap.get("id").toString();
        var milestone = milestone(id, Map.of("title", "Study plan"));
        int index = 0;
        for (LocalDate day = start; !day.isAfter(end); day = day.plusDays(1)) {
            if (day.getDayOfWeek().getValue() > days) continue;
            records.create("roadmap-items", Map.of("milestone_id", milestone.get("id"), "title", topics.get(index % topics.size()), "planned_date", day.toString(), "order_index", index));
            index++;
        }
        return Map.of("roadmap", roadmap, "days_created", index, "topics_detected", topics.size());
    }

    @DeleteMapping("/roadmaps/{id}")
    @Transactional
    public Map<String, Object> deleteRoadmap(@PathVariable String id) {
        records.get("roadmaps", id);
        var sub = "SELECT i.id FROM roadmap_items i JOIN milestones m ON m.id=i.milestone_id WHERE m.roadmap_id=?";
        jdbc.update("DELETE FROM check_ins WHERE roadmap_item_id IN (" + sub + ")", id);
        jdbc.update("DELETE FROM roadmap_items WHERE milestone_id IN (SELECT id FROM milestones WHERE roadmap_id=?)", id);
        jdbc.update("DELETE FROM milestones WHERE roadmap_id=?", id);
        return records.delete("roadmaps", id);
    }

    @PostMapping("/roadmaps/{id}/recovery")
    @Transactional
    public Map<String, Object> recover(@PathVariable String id, @RequestBody Map<String, Object> body) {
        var roadmap = records.get("roadmaps", id);
        String action = Objects.toString(body.get("action"), "");
        var detail = new LinkedHashMap<String, Object>();
        detail.put("action", action);
        switch (action) {
            case "pause", "resume" -> records.update("roadmaps", id, Map.of("status", action.equals("pause") ? "paused" : "active"));
            case "change_deadline", "move_unfinished" -> {
                LocalDate date;
                try { date = LocalDate.parse(Objects.toString(body.get("target_date"), "")); }
                catch (Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "A valid target date is required"); }
                detail.put("target_date", date.toString());
                if (action.equals("change_deadline")) records.update("roadmaps", id, Map.of("target_date", date.toString()));
                else {
                    var items = rows("SELECT i.id FROM roadmap_items i JOIN milestones m ON m.id=i.milestone_id WHERE m.roadmap_id=? AND i.status IN ('pending','in_progress') ORDER BY m.order_index,i.order_index", id);
                    var moved = new ArrayList<String>();
                    for (var item : items) {
                        String itemId = item.get("id").toString();
                        records.update("roadmap-items", itemId, Map.of("planned_date", date.toString()));
                        moved.add(itemId); date = date.plusDays(1);
                    }
                    detail.put("moved_item_ids", moved);
                }
            }
            case "split_item" -> {
                String itemId = Objects.toString(body.get("item_id"), "");
                var item = records.get("roadmap-items", itemId);
                var milestone = records.get("milestones", item.get("milestone_id").toString());
                if (!id.equals(milestone.get("roadmap_id"))) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Roadmap item not found");
                var titles = body.get("split_titles") instanceof List<?> list
                        ? list.stream().map(Object::toString).map(String::trim).filter(t -> !t.isEmpty()).toList() : List.<String>of();
                if (titles.size() < 2) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "At least two titles are required");
                records.update("roadmap-items", itemId, Map.of("status", "cancelled"));
                int index = ((Number)item.get("order_index")).intValue();
                jdbc.update("UPDATE roadmap_items SET order_index=order_index+? WHERE milestone_id=? AND order_index>?", titles.size(), item.get("milestone_id"), index);
                for (String title : titles) {
                    var values = new HashMap<String, Object>();
                    values.put("milestone_id", item.get("milestone_id")); values.put("title", title);
                    values.put("order_index", ++index); values.put("planned_date", item.get("planned_date"));
                    records.create("roadmap-items", values);
                }
                detail.put("item_id", itemId); detail.put("split_titles", titles);
            }
            default -> throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unsupported recovery action");
        }
        return Map.of("roadmap_id", id, "recovery", detail, "status", roadmap(id).get("status"));
    }

    @PostMapping("/reminders/{id}/dismiss")
    public Map<String, Object> dismiss(@PathVariable String id) {
        var reminder = records.get("reminders", id);
        String recurrence = Objects.toString(reminder.get("recurrence"), "none");
        int days = switch (recurrence) { case "daily" -> 1; case "weekly" -> 7; case "monthly" -> 30; default -> 0; };
        if (days == 0) return records.update("reminders", id, Map.of("enabled", false));
        try {
            var next = java.time.OffsetDateTime.parse(reminder.get("remind_at").toString());
            next = recurrence.equals("monthly") ? next.plusMonths(1) : next.plusDays(days);
            return records.update("reminders", id, Map.of("remind_at", next.toString()));
        } catch (Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid reminder date"); }
    }

    @PostMapping("/reminders/{id}/snooze")
    public Map<String, Object> snooze(@PathVariable String id, @RequestParam(defaultValue="10") int minutes) {
        if (minutes < 1 || minutes > 1440) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Minutes must be between 1 and 1440");
        return records.update("reminders", id, Map.of("remind_at", java.time.Instant.now().plusSeconds(minutes * 60L).toString()));
    }

    @GetMapping("/goals/{id}/progress")
    public Map<String, Object> progress(@PathVariable String id, @RequestParam(required=false) String today) {
        var goal = records.get("goals", id);
        LocalDate day;
        try { day = today == null ? LocalDate.now() : LocalDate.parse(today); }
        catch (Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid date"); }
        var activity = rows("SELECT activity_date, category FROM goal_activities WHERE goal_id=?", id);
        Set<LocalDate> active = new HashSet<>();
        int countToday = 0;
        for (var row : activity) {
            if ("goal_failed".equals(row.get("category"))) continue;
            try {
                var date = LocalDate.parse(row.get("activity_date").toString());
                if (!date.isAfter(day)) active.add(date);
                if (date.equals(day)) countToday++;
            } catch (Exception ignored) {}
        }
        int current = 0, longest = 0, run = 0;
        var anchor = active.contains(day) ? day : day.minusDays(1);
        while (active.contains(anchor.minusDays(current))) current++;
        LocalDate previous = null;
        for (var date : new TreeSet<>(active)) {
            run = previous != null && date.equals(previous.plusDays(1)) ? run + 1 : 1;
            longest = Math.max(longest, run); previous = date;
        }
        LocalDate created = day;
        try { created = LocalDate.parse(goal.get("created_at").toString().substring(0, 10)); } catch (Exception ignored) {}
        int tracked = Math.max(1, (int) ChronoUnit.DAYS.between(created, day) + 1);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("goal_id", id); result.put("activity_days", active.size()); result.put("activity_count_today", countToday);
        result.put("current_streak", current); result.put("longest_streak", longest);
        result.put("tracking_days", tracked); result.put("missed_days", Math.max(0, tracked-active.size()));
        result.put("last_activity_date", active.stream().max(LocalDate::compareTo).map(Object::toString).orElse(null));
        return result;
    }

    @PostMapping("/goals/{id}/activities")
    @Transactional
    public Map<String, Object> activity(@PathVariable String id, @RequestBody Map<String, Object> body) {
        records.get("goals", id);
        var values = new HashMap<>(body);
        values.put("goal_id", id);
        if (!values.containsKey("activity_date") || !values.containsKey("occurred_at"))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Activity date and time are required");
        if ("goal_checkin".equals(values.get("category"))) {
            var existing = rows("SELECT * FROM goal_activities WHERE goal_id=? AND activity_date=? AND category='goal_checkin' LIMIT 1", id, values.get("activity_date"));
            if (!existing.isEmpty()) return existing.getFirst();
        }
        return records.create("goal-activities", values);
    }

    @GetMapping("/goals/{id}/overview")
    public Map<String, Object> overview(@PathVariable String id) {
        var goal = records.get("goals", id);
        var result = new LinkedHashMap<>(progress(id, null));
        result.put("goal", goal);
        result.put("activities", rows("SELECT * FROM goal_activities WHERE goal_id=? ORDER BY occurred_at DESC LIMIT 100", id));
        result.put("checkins", rows("SELECT * FROM check_ins WHERE goal_id=? ORDER BY date DESC LIMIT 100", id));
        var maps = rows("SELECT * FROM roadmaps WHERE goal_id=?", id);
        var summaries = new ArrayList<Map<String, Object>>();
        for (var map : maps) summaries.add(Map.of("id", map.get("id"), "title", map.get("title"), "status", roadmap(map.get("id").toString()).get("status")));
        result.put("roadmaps", summaries);
        var history = new ArrayList<Map<String, Object>>();
        var active = new HashSet<String>();
        var failed = new HashSet<String>();
        for (var a : rows("SELECT activity_date, category FROM goal_activities WHERE goal_id=?", id)) {
            ("goal_failed".equals(a.get("category")) ? failed : active).add(Objects.toString(a.get("activity_date")));
        }
        for (int n = 27; n >= 0; n--) {
            String date = LocalDate.now().minusDays(n).toString();
            history.add(Map.of("date", date, "recorded", active.contains(date), "status", active.contains(date) ? "completed" : failed.contains(date) ? "failed" : "missed"));
        }
        result.put("daily_history", history);
        return result;
    }

    @PostMapping("/tasks/{id}/subtasks")
    public Map<String, Object> subtask(@PathVariable String id, @RequestBody Map<String, Object> body) {
        records.get("tasks", id);
        var values = new HashMap<>(body); values.put("task_id", id);
        return records.create("subtasks", values);
    }

    @GetMapping("/tasks/{id}/subtasks")
    public List<Map<String, Object>> subtasks(@PathVariable String id) {
        records.get("tasks", id);
        return rows("SELECT * FROM task_subtasks WHERE task_id=? ORDER BY created_at", id);
    }

    @PostMapping("/exams/{id}/topics")
    public Map<String, Object> topic(@PathVariable String id, @RequestBody Map<String, Object> body) {
        records.get("exams", id);
        var values = new HashMap<>(body); values.put("exam_id", id);
        return records.create("topics", values);
    }

    @GetMapping("/exams/{id}/topics")
    public List<Map<String, Object>> topics(@PathVariable String id) {
        records.get("exams", id);
        return rows("SELECT * FROM exam_topics WHERE exam_id=? ORDER BY unit_index, position", id);
    }

    @GetMapping("/progress/today")
    public Map<String, Object> today(@RequestParam(required=false) String today) {
        String day = today == null ? LocalDate.now().toString() : today;
        var targets = rows("SELECT i.id,i.title,m.roadmap_id,r.goal_id FROM roadmap_items i JOIN milestones m ON i.milestone_id=m.id JOIN roadmaps r ON r.id=m.roadmap_id WHERE r.status='active' AND i.status IN ('pending','in_progress') AND i.planned_date=? ORDER BY m.order_index,i.order_index", day);
        var tasks = rows("SELECT * FROM tasks WHERE status IN ('pending','in_progress') ORDER BY due_at");
        Map<String, Object> primary = null;
        for (var task : tasks) {
            String due = Objects.toString(task.get("due_at"), "");
            if ("high".equals(task.get("priority")) && !due.isEmpty() && due.substring(0, Math.min(10, due.length())).compareTo(day) < 0) {
                primary = new HashMap<>(task); primary.put("type", "task"); primary.put("reason", "overdue high-priority task"); break;
            }
        }
        if (primary == null && !targets.isEmpty()) {
            primary = new HashMap<>(targets.getFirst()); primary.put("type", "roadmap_item"); primary.put("reason", "today's roadmap target");
        }
        if (primary == null) for (var task : tasks) {
            if (Objects.toString(task.get("due_at"), "").startsWith(day) || "high".equals(task.get("priority"))) {
                primary = new HashMap<>(task); primary.put("type", "task"); primary.put("reason", "unfinished priority task"); break;
            }
        }
        var statuses = new ArrayList<Map<String, Object>>();
        for (var map : rows("SELECT * FROM roadmaps WHERE status='active'")) statuses.add((Map<String, Object>) roadmap(map.get("id").toString()).get("status"));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("date", day); result.put("today_targets", targets); result.put("primary_next_action", primary);
        result.put("roadmap_statuses", statuses);
        result.put("overdue", statuses.stream().filter(s -> Boolean.TRUE.equals(s.get("overdue"))).toList());
        result.put("attention", statuses.stream().filter(s -> !"ON_TRACK".equals(s.get("status"))).toList());
        return result;
    }

    @PostMapping("/check-ins")
    @Transactional
    public Map<String, Object> checkIn(@RequestBody Map<String, Object> body) {
        var values = new HashMap<>(body);
        String itemId = Objects.toString(values.get("roadmap_item_id"), "");
        String goalId = Objects.toString(values.get("goal_id"), "");
        if (itemId.isEmpty() && goalId.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Goal or roadmap item required");
        if (!goalId.isEmpty()) records.get("goals", goalId);
        if (!itemId.isEmpty()) records.get("roadmap-items", itemId);
        var result = records.create("check-ins", values);
        if (!itemId.isEmpty()) {
            String state = Objects.toString(values.get("result"), "");
            Object percent = values.getOrDefault("progress_percent", 0);
            var changes = new HashMap<String, Object>();
            changes.put("progress", "complete".equals(state) ? 100 : percent);
            changes.put("status", "complete".equals(state) ? "completed" : "partial".equals(state) ? "in_progress" : "pending");
            if ("complete".equals(state)) changes.put("completion_date", values.get("date"));
            records.update("roadmap-items", itemId, changes);
        }
        return result;
    }

    @PostMapping("/focus/sessions")
    public Map<String, Object> focus(@RequestBody Map<String, Object> body) {
        return records.create("study", body);
    }

    @GetMapping("/analytics/weekly/{date}")
    public Map<String, Object> weekly(@PathVariable String date) {
        LocalDate start;
        try { start = LocalDate.parse(date); }
        catch (Exception e) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid week date"); }
        LocalDate end = start.plusDays(6);
        int planned = 0, actual = 0;
        var days = new ArrayList<Map<String, Object>>();
        for (int i = 0; i < 7; i++) {
            String day = start.plusDays(i).toString();
            int p = jdbc.queryForObject("SELECT COALESCE(SUM(planned_minutes),0) FROM plans WHERE date(planned_start)=?", Integer.class, day);
            int a = jdbc.queryForObject("SELECT COALESCE(SUM(duration_minutes),0) FROM study_sessions WHERE date(started_at)=?", Integer.class, day);
            int d = jdbc.queryForObject("SELECT COALESCE(SUM(duration_minutes),0) FROM distraction_logs WHERE date(started_at)=?", Integer.class, day);
            planned += p; actual += a;
            days.add(Map.of("date", day, "planned_minutes", p, "actual_minutes", a, "distraction_minutes", d));
        }
        var statuses = new ArrayList<Map<String, Object>>();
        for (var map : rows("SELECT * FROM roadmaps WHERE status='active'"))
            statuses.add((Map<String, Object>) roadmap(map.get("id").toString()).get("status"));
        double expected = 0, progress = 0;
        int delay = 0, overdue = 0;
        for (var s : statuses) {
            expected += ((Number)s.get("expected_progress_percent")).doubleValue();
            progress += ((Number)s.get("progress_percent")).doubleValue();
            delay += ((Number)s.get("delay_items")).intValue();
            if (Boolean.TRUE.equals(s.get("overdue"))) overdue++;
        }
        var result = new LinkedHashMap<String, Object>();
        result.put("week_start", start.toString()); result.put("week_end", end.toString());
        result.put("days", days); result.put("total_planned_minutes", planned); result.put("total_actual_minutes", actual);
        result.put("roadmap_planned_percent", statuses.isEmpty() ? 0 : Math.round(expected / statuses.size() * 10) / 10.0);
        result.put("roadmap_actual_percent", statuses.isEmpty() ? 0 : Math.round(progress / statuses.size() * 10) / 10.0);
        result.put("roadmap_delay_items", delay); result.put("overdue_roadmaps", overdue);
        result.put("neglected_roadmaps", 0); result.put("postponed_actions", 0);
        result.put("roadmap_statuses", statuses);
        return result;
    }

    @GetMapping("/search")
    public List<Map<String, Object>> search(@RequestParam(defaultValue="") String q,
                                             @RequestParam(defaultValue="50") int limit) {
        String needle = q.trim().toLowerCase(Locale.ROOT);
        if (needle.isEmpty()) return List.of();
        var result = new ArrayList<Map<String, Object>>();
        var types = new LinkedHashMap<String, String>();
        types.put("tasks","task"); types.put("goals","goal"); types.put("events","event");
        types.put("notes","note"); types.put("projects","project"); types.put("plans","plan");
        types.put("habits","habit"); types.put("expenses","expense"); types.put("exams","exam");
        types.put("roadmaps","roadmap"); types.put("health-logs","health"); types.put("medicine","medicine");
        for (var type : types.entrySet()) {
            for (var row : records.list(type.getKey(), 500)) {
                String title = Objects.toString(row.getOrDefault("title",
                        row.getOrDefault("name", row.getOrDefault("metric", row.getOrDefault("medicine_name", "")))), "");
                String snippet = Objects.toString(row.getOrDefault("body", row.getOrDefault("description", row.getOrDefault("notes", ""))), "");
                if ((title + " " + snippet).toLowerCase(Locale.ROOT).contains(needle)) {
                    result.add(Map.of("id", row.get("id"), "type", type.getValue(), "title", title,
                            "snippet", snippet.substring(0, Math.min(180, snippet.length()))));
                    if (result.size() >= Math.max(1, Math.min(limit, 100))) return result;
                }
            }
        }
        return result;
    }
}
