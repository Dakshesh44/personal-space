package com.personalspace.service;

import com.personalspace.repository.RecordRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.util.*;

@Service
public class RecordService {
    private record Resource(String table, Set<String> columns, String order, String filter, String deletePolicy) {}
    private static final Map<String, Resource> RESOURCES = Map.of(
        "tasks", new Resource("tasks", Set.of("title", "description", "status", "priority", "planned_minutes", "due_at", "actual_minutes", "project_id", "goal_id", "roadmap_item_id"), "status, due_at", null, "delete"),
        "goals", new Resource("goals", Set.of("title", "description", "period", "target_date", "parent_goal_id", "status"), "updated_at DESC", null, "delete"),
        "events", new Resource("events", Set.of("title", "category", "start_at", "end_at", "recurrence", "recurrence_end", "duration_minutes", "status", "source_device_id", "privacy_class", "notes"), "start_at DESC", "deleted = 0", "soft"),
        "notes", new Resource("notes", Set.of("title", "body", "privacy_class", "goal_id", "roadmap_item_id", "task_id"), "updated_at DESC", null, "delete"),
        "projects", new Resource("projects", Set.of("name", "description", "status"), "updated_at DESC", null, "archive")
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
        String required = name.equals("projects") ? "name" : "title";
        if (create && (!(body.get(required) instanceof String text) || text.isBlank()))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, required + " is required");
        if (name.equals("goals") && create && (!(body.get("period") instanceof String period) || period.isBlank()))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "period is required");
        if (name.equals("events") && create && !(body.get("start_at") instanceof String))
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "start_at is required");
    }
    private ResponseStatusException missing(String name) { return new ResponseStatusException(HttpStatus.NOT_FOUND, name + " record not found"); }
    private List<String> sorted(Collection<String> values) { return new ArrayList<>(new TreeSet<>(values)); }
}
