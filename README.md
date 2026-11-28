# Payroll & Attendance System - TechVista Solutions (DBMS Capstone)

Full-lifecycle MySQL 8 + Flask application. Ek hi schema (Phase 1) Phase 2-5 me bina badle use hua hai.

## Project structure
```
sql/01_schema.sql         Phase 1  - 11 tables, PK/FK/CHECK/UNIQUE (3NF)
sql/02_routines.sql       Phase 2  - functions, procedures, triggers
sql/03_seed.sql           Phase 2  - 10 employees, Aug-Oct 2026 data, payroll
sql/04_reports.sql        Phase 3  - attendance summary, salary slip, late marks
sql/04b_optimization.sql  Phase 3  - indexes + EXPLAIN before/after
sql/05_security.sql       Phase 4  - roles hr_role / emp_role, DB users, read-only procedures
sql/06_tests.sql          Phase 4  - valid / invalid / boundary tests
app/                      Phase 5  - Flask web UI (role-based)
```

## Setup (order me)
1. MySQL 8 install, phir root se: `source` karo 01, 02, 03, 04, 04b, 05 files (is order me).
2. `cd app` -> `pip install -r requirements.txt`
3. `python seed_users.py` (root password poochhega) - login accounts banata hai
4. `python app.py` -> browser me http://127.0.0.1:5000

## Demo logins (password sabka `Welcome@123`)
| Username | Role |
|---|---|
| anita | HR_ADMIN (full access) |
| priya, aman, neha, ... | EMPLOYEE (sirf apna attendance/payslip/leaves) |

## Security design
- Do DB accounts: `app_hr` (hr_role: ALL on payroll_db) aur `app_emp` (emp_role: sirf EXECUTE on 4 read-only procedures, koi table access nahi).
- Web app me employee ka `emp_id` hamesha server-side session se aata hai, URL/form se nahi.
- HR routes pe employee ko 403 milta hai.
- Passwords werkzeug hash (scrypt) me store hain.
- Limitation: "sirf apna record" ki guarantee app layer deta hai; DB layer pe employee account sirf allowed procedures chala sakta hai.

## Transactions
sp_generate_payroll, sp_revise_salary, sp_mark_paid: START TRANSACTION ... COMMIT, EXIT HANDLER me ROLLBACK + RESIGNAL.
sp_run_payroll har employee ko alag transaction me chalata hai (ek ka fail hona baaki ko nahi rokta).

## Testing
`mysql -u root -p -n --force --table < sql\06_tests.sql > test_output.txt 2>&1`
Unauthorized access test (login: `mysql -u app_emp -p payroll_db`):
```
SELECT * FROM payroll;            -- ERROR 1142 SELECT denied
DELETE FROM employee;             -- ERROR 1142
CALL sp_run_payroll(10, 2026);    -- ERROR 1370 EXECUTE denied
CALL sp_my_payslip(3, 10, 2026);  -- allowed
```

## Real-world use cases / scaling
- Mid-size IT firm: monthly payroll run for hundreds of employees in one call; payslips and late-mark reports for HR.
- Scaling to a larger firm: partition `attendance` by month, read replicas for reports, biometric/HRMS feed into `attendance`, per-employee DB users or row-level views for stricter isolation, tax_slab table updated yearly without code change.
- Salary history (`salary_structure` with effective dates) and payroll snapshots keep old payslips unchanged after a revision.

## Demo data note
Tax slabs are simplified and illustrative. Attendance is randomly generated.
