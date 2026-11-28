USE payroll_db;
-- Chalane ka tareeka (cmd se, mysql> ke andar se nahi):
--   mysql -u root -p -n --force --table < sql\06_tests.sql > test_output.txt 2>&1
-- Har test ke upar label hai, aur error wahi dikhega jo expected hai.

SELECT '--- T1 VALID: new attendance (expect row)' AS test;
START TRANSACTION;
INSERT INTO attendance (emp_id,att_date,check_in,check_out,status) VALUES (3,'2026-11-27','09:40:00','18:45:00','PRESENT');
SELECT emp_id, att_date, check_in, check_out, status FROM attendance WHERE emp_id=3 AND att_date='2026-11-27';

SELECT '--- T2 INVALID: duplicate attendance (expect ERROR 1062)' AS test;
INSERT INTO attendance (emp_id,att_date,check_in,check_out,status) VALUES (3,'2026-11-27','09:00:00','18:00:00','PRESENT');

SELECT '--- T3 INVALID: check-out before check-in (expect trigger error)' AS test;
INSERT INTO attendance (emp_id,att_date,check_in,check_out,status) VALUES (4,'2026-11-27','18:00:00','09:00:00','PRESENT');

SELECT '--- T4 INVALID: future date (expect trigger error)' AS test;
INSERT INTO attendance (emp_id,att_date,check_in,check_out,status) VALUES (4,'2030-01-01','09:30:00','18:30:00','PRESENT');

SELECT '--- T5 INVALID: PRESENT without check-in (expect trigger error)' AS test;
INSERT INTO attendance (emp_id,att_date,status) VALUES (4,'2026-11-27','PRESENT');

SELECT '--- T6 INVALID: mark PRESENT on approved leave day (expect trigger error)' AS test;
UPDATE attendance SET status='PRESENT', check_in='09:30:00', check_out='18:30:00' WHERE emp_id=3 AND att_date='2026-08-12';

SELECT '--- T7 INVALID: overlapping approved leave (expect trigger error)' AS test;
INSERT INTO leave_request (emp_id,leave_type_id,start_date,end_date,status,applied_on,approved_by) VALUES (3,1,'2026-08-13','2026-08-14','APPROVED','2026-08-10',2);

SELECT '--- T8 BOUNDARY VALID: leave starting the day after existing leave (expect success)' AS test;
INSERT INTO leave_request (emp_id,leave_type_id,start_date,end_date,status,applied_on,approved_by) VALUES (3,1,'2026-08-14','2026-08-14','APPROVED','2026-08-10',2);
SELECT leave_id, emp_id, start_date, end_date, status FROM leave_request WHERE emp_id=3;

SELECT '--- T9 INVALID: end_date before start_date (expect CHECK constraint error)' AS test;
INSERT INTO leave_request (emp_id,leave_type_id,start_date,end_date,applied_on) VALUES (4,1,'2026-12-10','2026-12-05','2026-11-20');

SELECT '--- T10 INVALID: employee approving own leave (expect trigger error)' AS test;
UPDATE leave_request SET status='APPROVED', approved_by=10 WHERE emp_id=10 AND status='PENDING';

SELECT '--- T11 INVALID: foreign key, non-existent employee (expect ERROR 1452)' AS test;
INSERT INTO attendance (emp_id,att_date,check_in,check_out,status) VALUES (999,'2026-11-27','09:30:00','18:30:00','PRESENT');
ROLLBACK;

SELECT '--- T12 INVALID: negative salary (expect Basic salary must be positive)' AS test;
CALL sp_revise_salary(4, -5000, 1000, 1000, '2026-11-01');

SELECT '--- T13 BOUNDARY: zero salary (expect rejected)' AS test;
CALL sp_revise_salary(4, 0, 0, 0, '2026-11-01');
SELECT emp_id, basic, effective_from, effective_to FROM salary_structure WHERE emp_id=4;

SELECT '--- T14 INVALID: duplicate payroll (expect Payroll already generated)' AS test;
CALL sp_generate_payroll(3, 10, 2026);

SELECT '--- T15 INVALID: payroll without salary structure (expect No salary structure found)' AS test;
INSERT INTO employee (first_name,email,hire_date,dept_id,shift_id) VALUES ('Test','t@x.example','2026-01-01',1,1);
SET @tid = LAST_INSERT_ID();
CALL sp_generate_payroll(@tid, 10, 2026);
SELECT COUNT(*) AS payroll_rows_for_test_emp FROM payroll WHERE emp_id=@tid;
DELETE FROM employee WHERE emp_id=@tid;

SELECT '--- T16 BOUNDARY: tax function (expect 0.00, 0.05, 20000.00, 50000.00)' AS test;
SELECT fn_calc_tax(300000) AS t_300000, fn_calc_tax(300001) AS t_300001, fn_calc_tax(700000) AS t_700000, fn_calc_tax(1000000) AS t_1000000;
SELECT '--- T16b INVALID: negative income (expect Income cannot be negative)' AS test;
SELECT fn_calc_tax(-1);

SELECT '--- T17 VALID: finalize Aug payroll' AS test;
CALL sp_mark_paid(8, 2026);
SELECT '--- T17b INVALID: edit PAID payroll (expect PAID payroll is immutable)' AS test;
UPDATE payroll SET net_pay = 999999 WHERE pay_month=8 AND pay_year=2026 AND emp_id=3;

SELECT '--- T17c INVALID: finalize again (expect No DRAFT payroll to finalize)' AS test;
CALL sp_mark_paid(8, 2026);

SELECT '--- DONE ---' AS test;
