package main

import "core:fmt"
import "core:net"
import "core:encoding/json"
import "openssl"
import "database"
import "password"
import "jwt"

// Login request body
Login_Request :: struct {
    username: string,
    password: string,
}

// Login response
Login_Response :: struct {
    success: bool,
    token: string,
    user_id: string,
    error: string,
}

// Handle login request
handle_login :: proc(db: ^database.DB_Connection, body: string) -> Login_Response {
    
    // Parse JSON body
    login_req: Login_Request
    err := json.unmarshal(transmute([]u8)body, &login_req, allocator = context.temp_allocator)
    if err != nil {
        return Login_Response{
            success = false,
            error = "Invalid JSON",
        }
    }
    
    // Get user from database
    user, user_ok := database.get_user_by_username(db, login_req.username)
    if !user_ok {
        return Login_Response{
            success = false,
            error = "Invalid credentials",
        }
    }

    defer delete(user.username)
    defer delete(user.password_hash)
    
    // Verify password
    if !password.verify_password(login_req.password, user.password_hash) {
        return Login_Response{
            success = false,
            error = "Invalid credentials",
        }
    }
    
    // Generate JWT
    token, token_ok := jwt.generate_jwt(user.id)
    if !token_ok {
        return Login_Response{
            success = false,
            error = "Token generation failed",
        }
    }
    
    return Login_Response{
        success = true,
        token = token,
        user_id = user.id,
    }
}