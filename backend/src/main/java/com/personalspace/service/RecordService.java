package com.personalspace.service;

import com.personalspace.repository.RecordRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.util.*;

@Service
public class RecordService {
    private record Resource(String table, Set<String> columns, String order, String filter, String deletePolicy) {}
    private static final Map<String, Resource> RESOURCES = Map.ofEntries(
        Map.entry("tasks", new Resource("tasks", Set.of("title", "description", "status", "priority", "planned_minutes", "due_at", "actual_minutes", "project_id", "goal_id", "roadmap_item_id"), "status, due_at", null, "delete")),
        Map.entry("goals", new Resource("goals", Set.of("title", "description", "period", "target_date", "parent_goal_id", "status"), "updated_at DESC", null, "delete")),
        Map.entry("events", new Resource("events", Set.of("title", "category", "start_at", "end_at", "recurrence", "recurrence_end", "duration_minutes", "status", "source_device_id", "privacy_class", "notes"), "start_at DESC", "deleted = 0", "soft")),
        Map.entry("notes", new Resource("notes", Set.of("title", "body", "privacy_class", "goal_id", "roadmap_item_id", "task_id"), "updated_at DESC", null, "delete")),
        Map.entry("projects", new Resource("projects", Set.of("name", "description", "status"), "updated_at DESC", null, "archive")),
        Map.entry("expenses", new Resource("expenses", Set.of("title", "amount", "currency", "category", "spent_at", "notes"), "spent_at DESC", null, "delete")),
        Map.entry("shopping_items", new Resource("shopping_items", Set.of("title", "quantity", "category", "status", "notes"), "status, updated_at DESC", null, "delete")),
        Map.entry("habits", new Resource("habits", Set.of("name", "cadence", "active"), "active DESC, name", null, "habit")),
        Map.entry("health-logs", new Resource("health_logs", Set.of("logged_at", "metric", "value", "unit", "notes", "privacy_class"), "logged_at DESC", null, "delete")),
        Map.entry("medicine", new Resource("medicine_records", Set.of("medicine_name", "scheduled_at", "taken_at", "status", "dose", "notes", "privacy_class"), "COALESCE(taken_at, scheduled_at, created_at) DESC", null, "delete")),
        Map.entry("plans", new Resource("plans", Set.of("title", "planned_start", "planned_end", "planned_minutes", "linked_task_id", "category", "status"), "planned_start DESC", null, "delete")),
        Map.entry("study", new Resource("study_sessions", Set.of("subject", "started_at", "ended_at", "duration_minutes", "notes", "goal_id", "roadmap_item_id", "task_id"), "started_at DESC", null, "delete")),
        Map.entry("distractions", new Resource("distraction_logs", Set.of("app_name", "category", "started_at", "duration_minutes", "duration_seconds", "notes"), "started_at DESC", null, "delete")),
        Map.entry("reminders", new Resource("reminders", Set.of("title", "remind_at", "category", "recurrence", "enabled", "notes"), "remind_at", null, "delete")),
        Map.entry("exams", new Resource("exams", Set.of("title", "subject", "date", "target_score", "status", "notes", "unit_count"), "date DESC", null, "delete")),
        Map.entry("topics", new Resource("exam_topics", Set.of("exam_id", "title", "confidence_level", "status", "unit_index", "position", "importance", "difficult", "revision_needed", "personal_notes"), "unit_index, position", null, "delete")),
        Map.entry("roadmaps", new Resource("roadmaps", Set.of("goal_id", "title", "start_date", "target_date", "pace_type", "status"), "created_at DESC", null, "delete")),
        Map.entry("milestones", new Resource("milestones", Set.of("roadmap_id", "title", "order_index", "planned_start", "planned_end", "status"), "order_index", null, "delete")),
        Map.entry("roadmap-items", new Resource("roadmap_items", Set.of("milestone_id", "title", "order_index", "planned_date", "completion_date", "status", "progress"), "order_index", null, "delete")),
        Map.entry("subtasks", new Resource("task_subtasks", Set.of("task_id", "title", "status", "completed_at"), "created_at", null, "delete")),
        Map.entry("goal-activities", new Resource("goal_activities", Set.of("goal_id", "activity", "activity_date", "occurred_at", "duration_minutes", "category"), "occurred_at DESC", null, "delete")),
        Map.entry("check-ins", new Resource("check_ins", Set.of("goal_id", "roadmap_item_id", "date", "result", "progress_percent", "reason", "note"), "date DESC", null, "delete"))
    );

    private final RecordRepository repository;
    public RecordService(RecordRepository repository) { this.repository = repository; }

    public List<Map<String, Object>> list(String name, int limit) {
        Resource spec = spec(name);
        if (limit < 1 || limit > 500) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "limit must be between 1 and 500");
        return repository.list(spec.table(), spec.filter(), spec.order(), limit);
    }
    public Map<String, Object> get(String name, String id) {
        Resource spec = spec(name);
        return find(spec, id).orElseThrow(() -> missing(name));
    }
    public Map<String, Object> create(String name, Map<String, Object> body) {
        Resource spec = spec(name);
        validate(name, body, spec, true);
        String id = Objects.toString(body.getOrDefault("id", UUID.randomUUID().toString()));
        List<String> columns = sorted(body.keySet());
        columns.remove("id");
        List<Object> values = columns.stream().map(body::get).toList();
        repository.insert(spec.table(), id, columns, values);
        return find(spec, id).orElseThrow(() -> new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Created record could not be loaded"));
    }
    public Map<String, Object> update(String name, String id, Map<String, Object> body) {
        Resource spec = spec(name);
        if (find(spec, id).isEmpty()) throw missing(name);
        validate(name, body, spec, false);
        if (body.isEmpty()) return find(spec, id).orElseThrow();
        List<String> columns = sorted(body.keySet());
        repository.update(spec.table(), id, columns, columns.stream().map(body::get).toList());
        return find(spec, id).orElseThrow(() -> missing(name));
    }
    public Map<String, Object> delete(String name, String id) {
        Resource spec = spec(name);
        if (find(spec, id).isEmpty()) throw missing(name);
        switch (spec.deletePolicy()) {
            case "soft" -> repository.softDeleteEvent(id);
            case "archive" -> repository.archiveProject(id);
            case "habit" -> repository.deleteHabit(id);
            default -> repository.delete(spec.table(), id);
        }
        return Map.of("deleted", true, "id", id);
    }

    private Optional<Map<String, Object>> find(Resource spec, String id) { return repository.find(spec.table(), id, spec.filter()); }
    private Resource spec(String name) {
        Resource result = RESOURCES.get(name);
        if (result == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Resource not found");
        return result;
    }
    private void validate(String name, Map<String, Object> body, Resource spec, boolean create) {
        if (body == null || body.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Request body must not be empty");
        Set<String> invalid = new HashSet<>(body.keySet());
        invalid.removeAll(spec.columns());
        if (create) invalid.remove("id");
        if (!invalid.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unsupported fields: " + String.join(", ", invalid));
        String required = switch (name) {
            case "projects", "habits" -> "name";
            case "health-logs" -> "metric";
            case "medicine" -> "medicine_name";
            case "study" -> "subject";
            case "distractions" -> "app_name";
            case "goal-activities" -> "activity";
            case "check-ins" -> "result";
            default -> "title";
        };
        if (create && (!(body.get(required) instanceof String text) || text.isBlank()))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, required + " is required");
        if (name.equals("goals") && create && (!(body.get("period") instanceof String period) || period.isBlank()))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "period is required");
        if (name.equals("events") && create && !(body.get("start_at") instanceof String))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "start_at is required");
        if (create && name.equals("reminders") && !(body.get("remind_at") instanceof String))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "remind_at is required");
        if (name.equals("health-logs") && create && !(body.get("logged_at") instanceof String))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "logged_at is required");
        if (name.equals("plans") && create && !(body.get("planned_start") instanceof String))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "planned_start is required");
        if ((name.equals("study") || name.equals("distractions")) && create &&
                !(body.get("started_at") instanceof String))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "started_at is required");
        if (name.equals("medicine") && create && body.get("status") != null &&
                !Set.of("scheduled", "taken", "missed").contains(body.get("status")))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "status must be scheduled, taken, or missed");
        if (name.equals("expenses")) {
            Object amount = body.get("amount");
            boolean validAmount = amount instanceof Number number &&
                    Double.isFinite(number.doubleValue()) && number.doubleValue() > 0;
            if (create && !validAmount)
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "amount must be greater than zero");
            if (create && (!(body.get("spent_at") instanceof String spentAt) || spentAt.isBlank()))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "spent_at is required");
            Object currency = body.get("currency");
            if (currency != null && (!(currency instanceof String code) || code.length() != 3))
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "currency must be a 3-letter code");
        }
    }
    private ResponseStatusException missing(String name) { return new ResponseStatusException(HttpStatus.NOT_FOUND, name + " record not found"); }
    private List<String> sorted(Collection<String> values) { return new ArrayList<>(new TreeSet<>(values)); }
}
