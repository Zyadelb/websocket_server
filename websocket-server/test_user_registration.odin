package main

// import "core:fmt"
// import "database"
// import "password"

// main :: proc() {
//     fmt.println("=== User Registration Test ===\n")
    
//     // Connect to database
//     db, ok := database.connect(
//         host = "localhost",
//         port = 5432,
//         dbname = "testing_db",
//         user = "test_user",
//         password = "EarlyBuilder",
//     )
//     if !ok {
//         fmt.println("✗ Database connection failed")
//         return
//     }
//     defer database.disconnect(&db)
    
//     // Test 1: Create user
//     username := "alice"
//     pwd := "alice_password_123"
    
//     pwd_hash, hash_ok := password.hash_password(pwd)
//     if !hash_ok {
//         fmt.println("✗ Failed to hash password")
//         return
//     }
//     defer delete(pwd_hash)
    
//     user_id, create_ok := database.create_user(&db, username, pwd_hash)
//     if !create_ok {
//         fmt.println("✗ Failed to create user")
//         return
//     }
//     defer delete(user_id)
    
//     fmt.printfln("✓ User created with ID: %s", user_id)
    
//     // Test 2: Retrieve user
//     user, get_ok := database.get_user_by_username(&db, username)
//     if !get_ok {
//         fmt.println("✗ Failed to retrieve user")
//         return
//     }
//     defer delete(user.id)
//     defer delete(user.username)
//     defer delete(user.password_hash)
    
//     fmt.printfln("✓ User retrieved: %s", user.username)
    
//     // Test 3: Verify password
//     if password.verify_password(pwd, user.password_hash) {
//         fmt.println("✓ Password verified successfully")
//     } else {
//         fmt.println("✗ Password verification failed!")
//     }
    
//     // Test 4: SQL injection attempt (should be safe now)
//     malicious_username := "admin' OR '1'='1"
//     _, malicious_ok := database.get_user_by_username(&db, malicious_username)
//     if !malicious_ok {
//         fmt.println("✓ SQL injection attempt blocked")
//     } else {
//         fmt.println("✗ SQL injection vulnerability!")
//     }
    
//     fmt.println("\n✓✓✓ All tests passed!")
// }