package com.personalspace.repository;

import java.util.List;
import java.util.Map;
import java.util.Optional;

public interface RecordRepository {
    List<Map<String, Object>> list(String table, String filter, String order, int limit);
    Optional<Map<String, Object>> find(String table, String id, String filter);
    void insert(String table, String id, List<String> columns, List<Object> values);
    void update(String table, String id, List<String> columns, List<Object> values);
    void softDeleteEvent(String id);
    void archiveProject(String id);
    void deleteHabit(String id);
    void delete(String table, String id);
}
