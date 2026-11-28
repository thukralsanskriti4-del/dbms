# Ek baar chalana hai: python seed_users.py
# Har employee ke liye login banata hai. username = first name (small letters), password = Welcome@123
# emp_id 1 (Anita) HR_ADMIN hai, baaki EMPLOYEE.
import getpass
import mysql.connector
from werkzeug.security import generate_password_hash

pwd = getpass.getpass("MySQL root password: ")
cn = mysql.connector.connect(user="root", password=pwd, host="localhost", database="payroll_db")
cur = cn.cursor()
cur.execute("SELECT emp_id, LOWER(first_name) FROM employee ORDER BY emp_id")
people = cur.fetchall()
for emp_id, uname in people:
    role = "HR_ADMIN" if emp_id == 1 else "EMPLOYEE"
    cur.execute("INSERT IGNORE INTO app_user (emp_id, username, password_hash, role) VALUES (%s,%s,%s,%s)",
                (emp_id, uname, generate_password_hash("Welcome@123"), role))
    print(f"{uname:10s} {role}")
cn.commit()
cur.close()
cn.close()
print("Done. Password sabka: Welcome@123")
