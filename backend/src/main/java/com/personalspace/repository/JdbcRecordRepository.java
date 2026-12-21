package com.personalspace.repository;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.util.*;

@Repository
public class JdbcRecordRepository implements RecordRepository {
    private final JdbcTemplate jdbc;
    public JdbcRecordRepository(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    private Map<String, Object> normalize(Map<String, Object> row) {
        for (String key : Set.of("active", "enabled", "difficult", "revision_needed", "deleted")) {
            Object value = row.get(key);
            if (value instanceof Number number) row.put(key, number.intValue() != 0);
        }
        return row;
    }

    @Override
    public List<Map<String, Object>> list(String table, String filter, String order, int limit) {
        String where = filter == null ? "" : " WHERE " + filter;
        return jdbc.queryForList("SELECT * FROM " + table + where + " ORDER BY " + order + " LIMIT ?", limit)
                .stream().map(this::normalize).toList();
    }

    @Override
    public Optional<Map<String, Object>> find(String table, String id, String filter) {
        String where = filter == null ? "" : " AND " + filter;
        return jdbc.queryForList("SELECT * FROM " + table + " WHERE id = ?" + where, id).stream().map(this::normalize).findFirst();
    }

    @Override
    public void insert(String table, String id, List<String> columns, List<Object> values) {
        String columnSql = String.join(", ", columns);
        String marks = String.join(", ", Collections.nCopies(columns.size(), "?"));
        List<Object> arguments = new ArrayList<>();
        arguments.add(id);
        arguments.addAll(values);
        jdbc.update("INSERT INTO " + table + " (id, " + columnSql + ") VALUES (?, " + marks + ")", arguments.toArray());
    }

    @Override
    public void update(String table, String id, List<String> columns, List<Object> values) {
        String assignments = String.join(", ", columns.stream().map(name -> name + " = ?").toList());
        List<Object> arguments = new ArrayList<>(values);
        arguments.add(id);
        jdbc.update("UPDATE " + table + " SET " + assignments + ", updated_at = CURRENT_TIMESTAMP WHERE id = ?", arguments.toArray());
    }

    @Override public void softDeleteEvent(String id) {
        jdbc.update("UPDATE events SET deleted = 1, updated_at = CURRENT_TIMESTAMP WHERE id = ?", id);
    }
    @Override public void archiveProject(String id) {
        jdbc.update("UPDATE projects SET status = 'archived', updated_at = CURRENT_TIMESTAMP WHERE id = ?", id);
    }
    @Override public void deleteHabit(String id) {
        jdbc.update("DELETE FROM habit_logs WHERE habit_id = ?", id);
        jdbc.update("DELETE FROM habits WHERE id = ?", id);
    }
    @Override public void delete(String table, String id) { jdbc.update("DELETE FROM " + table + " WHERE id = ?", id); }
}
