package com.personalspace.service;

import com.personalspace.repository.RecordRepository;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import java.util.*;

import static org.junit.jupiter.api.Assertions.*;

class RecordServiceTest {
    private final InMemoryRecordRepository repository = new InMemoryRecordRepository();
    private final RecordService service = new RecordService(repository);

    @Test
    void createsAllowedTaskFields() {
        Map<String, Object> result = service.create("tasks", Map.of("title", "Read", "status", "pending"));
        assertEquals("Read", result.get("title"));
        assertEquals("tasks", repository.lastTable);
        assertEquals(List.of("status", "title"), repository.lastColumns);
    }

    @Test
    void rejectsUnknownResourceAndFieldsBeforePersistence() {
        ResponseStatusException resource = assertThrows(ResponseStatusException.class,
                () -> service.list("tasks; DROP TABLE tasks", 10));
        assertEquals(HttpStatus.NOT_FOUND, resource.getStatusCode());

        ResponseStatusException field = assertThrows(ResponseStatusException.class,
                () -> service.create("tasks", Map.of("title", "Read", "unsafe", "value")));
        assertEquals(HttpStatus.BAD_REQUEST, field.getStatusCode());
        assertEquals(0, repository.calls);
    }

    @Test
    void rejectsOutOfRangeListLimit() {
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> service.list("tasks", 501));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
        assertEquals(0, repository.calls);
    }

    @Test
    void rejectsNonFiniteExpenseAmounts() {
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> service.create("expenses", Map.of(
                        "title", "Invalid",
                        "amount", Double.NaN,
                        "spent_at", "2026-01-01")));

        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
        assertEquals(0, repository.calls);
    }

    private static final class InMemoryRecordRepository implements RecordRepository {
        private final Map<String, Map<String, Object>> rows = new HashMap<>();
        private String lastTable;
        private List<String> lastColumns = List.of();
        private int calls;

        @Override public List<Map<String, Object>> list(String table, String filter, String order, int limit) {
            calls++;
            return rows.values().stream().limit(limit).toList();
        }
        @Override public Optional<Map<String, Object>> find(String table, String id, String filter) {
            calls++;
            return Optional.ofNullable(rows.get(id));
        }
        @Override public void insert(String table, String id, List<String> columns, List<Object> values) {
            calls++;
            lastTable = table;
            lastColumns = List.copyOf(columns);
            Map<String, Object> row = new HashMap<>();
            row.put("id", id);
            for (int i = 0; i < columns.size(); i++) row.put(columns.get(i), values.get(i));
            rows.put(id, row);
        }
        @Override public void update(String table, String id, List<String> columns, List<Object> values) { calls++; }
        @Override public void softDeleteEvent(String id) { calls++; }
        @Override public void archiveProject(String id) { calls++; }
        @Override public void deleteHabit(String id) { calls++; }
        @Override public void delete(String table, String id) { calls++; rows.remove(id); }
    }
}
