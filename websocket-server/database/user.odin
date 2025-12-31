package database

import "postgres"
import "core:fmt"
import "core:strings"

User :: struct {
    id: string,
    username: string,
    password_hash: string,
}

// Get user by username (SQL injection safe)
get_user_by_username :: proc(db: ^DB_Connection, username: string) -> (user: User, ok: bool) {
    
    query := cstring("SELECT id, username, password_hash FROM users WHERE username = $1")
    
    // Convert username to cstring
    username_cstr := strings.clone_to_cstring(username, context.temp_allocator)
    
    // Prepare parameters
    param_values := [1]cstring{username_cstr}
    
    result := postgres.PQexecParams(
        db.conn,
        query,
        1,                          // 1 parameter
        nil,                        // Let server infer types
        raw_data(param_values[:]),  // Parameter values
        nil,                        // Text format (default)
        nil,                        // Text format for all
        0,                          // Text format result
    )
    defer postgres.PQclear(result)
    
    status := postgres.PQresultStatus(result)
    if status != .PGRES_TUPLES_OK {
        error_msg := postgres.PQresultErrorMessage(result)
        fmt.eprintfln("Query failed: %s", error_msg)
        return {}, false
    }
    
    nrows := postgres.PQntuples(result)
    if nrows == 0 {
        return {}, false
    }
    
    // Extract data
    id := postgres.PQgetvalue(result, 0, 0)
    username_result := postgres.PQgetvalue(result, 0, 1)
    password_hash := postgres.PQgetvalue(result, 0, 2)
    
    user = User {
        id = strings.clone(string(id)),
        username = strings.clone(string(username_result)),
        password_hash = strings.clone(string(password_hash)),
    }
    
    return user, true
}

// Create user (SQL injection safe)
create_user :: proc(db: ^DB_Connection, username: string, password_hash: string) -> (user_id: string, ok: bool) {
    
    query := cstring("INSERT INTO users (username, password_hash) VALUES ($1, $2) RETURNING id")
    
    // Convert to cstrings
    username_cstr := strings.clone_to_cstring(username, context.temp_allocator)
    hash_cstr := strings.clone_to_cstring(password_hash, context.temp_allocator)
    
    // Prepare parameters
    param_values := [2]cstring{username_cstr, hash_cstr}
    
    result := postgres.PQexecParams(
        db.conn,
        query,
        2,                          // 2 parameters
        nil,
        raw_data(param_values[:]),
        nil,
        nil,
        0,
    )
    defer postgres.PQclear(result)
    
    status := postgres.PQresultStatus(result)
    if status != .PGRES_TUPLES_OK {
        error_msg := postgres.PQresultErrorMessage(result)
        fmt.eprintfln("Create user failed: %s", error_msg)
        return "", false
    }
    
    id := postgres.PQgetvalue(result, 0, 0)
    user_id = strings.clone(string(id))
    
    return user_id, true
}