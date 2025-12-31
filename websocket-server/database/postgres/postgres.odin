package postgres

// Import libpq
foreign import pq "system:pq"

// Opaque types
PGconn :: struct {}
PGresult :: struct {}

// Connection status
ConnStatusType :: enum i32 {
    CONNECTION_OK,
    CONNECTION_BAD,
    // ... other statuses
}

// Result status
ExecStatusType :: enum i32 {
    PGRES_EMPTY_QUERY,
    PGRES_COMMAND_OK,
    PGRES_TUPLES_OK,
    PGRES_FATAL_ERROR,
    // ... other statuses
}

foreign pq {
    // Connection
    PQconnectdb :: proc(conninfo: cstring) -> ^PGconn ---
    PQstatus :: proc(conn: ^PGconn) -> ConnStatusType ---
    PQerrorMessage :: proc(conn: ^PGconn) -> cstring ---
    PQfinish :: proc(conn: ^PGconn) ---
    
    // Query execution
    PQexec :: proc(conn: ^PGconn, command: cstring) -> ^PGresult ---
    PQexecParams :: proc(
        conn: ^PGconn,
        command: cstring,
        nParams: i32,
        paramTypes: [^]u32,
        paramValues: [^]cstring,
        paramLengths: [^]i32,
        paramFormats: [^]i32,
        resultFormat: i32,
    ) -> ^PGresult ---
    
    // Result handling
    PQresultStatus :: proc(res: ^PGresult) -> ExecStatusType ---
    PQresultErrorMessage :: proc(res: ^PGresult) -> cstring ---
    PQntuples :: proc(res: ^PGresult) -> i32 ---
    PQnfields :: proc(res: ^PGresult) -> i32 ---
    PQgetvalue :: proc(res: ^PGresult, row: i32, col: i32) -> cstring ---
    PQclear :: proc(res: ^PGresult) ---
}