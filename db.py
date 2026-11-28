import mysql.connector

# Do alag DB accounts (05_security.sql me bane hain): HR full access, Employee sirf read-only procedures
CREDS = {"HR_ADMIN": ("app_hr", "Hr@Strong#123"),
         "EMPLOYEE": ("app_emp", "Emp@Strong#123")}


def conn(role):
    user, pwd = CREDS[role]
    return mysql.connector.connect(user=user, password=pwd, host="localhost", database="payroll_db")


def call(role, proc, args=()):
    cn = conn(role)
    cur = cn.cursor(dictionary=True)
    try:
        cur.callproc(proc, args)
        rows = []
        for r in cur.stored_results():
            rows += r.fetchall()
        cn.commit()
        return rows
    finally:
        cur.close()
        cn.close()


def query(role, sql, params=()):
    cn = conn(role)
    cur = cn.cursor(dictionary=True)
    try:
        cur.execute(sql, params)
        return cur.fetchall()
    finally:
        cur.close()
        cn.close()


def execute(role, sql, params=()):
    cn = conn(role)
    cur = cn.cursor()
    try:
        cur.execute(sql, params)
        cn.commit()
    except mysql.connector.Error:
        cn.rollback()
        raise
    finally:
        cur.close()
        cn.close()
