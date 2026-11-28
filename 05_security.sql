USE payroll_db;
DELIMITER $$

DROP PROCEDURE IF EXISTS sp_get_login$$
CREATE PROCEDURE sp_get_login(IN p_user VARCHAR(50))
  SELECT u.emp_id, u.username, u.password_hash, u.role,
         CONCAT(e.first_name,' ',e.last_name) AS full_name
  FROM app_user u JOIN employee e ON e.emp_id = u.emp_id
  WHERE u.username = p_user AND e.status = 'ACTIVE'$$

DROP PROCEDURE IF EXISTS sp_my_attendance$$
CREATE PROCEDURE sp_my_attendance(IN p_emp INT, IN p_month INT, IN p_year INT)
BEGIN
  DECLARE v_start DATE DEFAULT MAKEDATE(p_year,1) + INTERVAL (p_month-1) MONTH;
  SELECT att_date, check_in, check_out, status FROM attendance
  WHERE emp_id = p_emp AND att_date BETWEEN v_start AND LAST_DAY(v_start)
  ORDER BY att_date;
END$$

DROP PROCEDURE IF EXISTS sp_my_payslip$$
CREATE PROCEDURE sp_my_payslip(IN p_emp INT, IN p_month INT, IN p_year INT)
BEGIN
  CALL sp_rpt_salary_slip(p_emp, p_month, p_year);
END$$

DROP PROCEDURE IF EXISTS sp_my_leaves$$
CREATE PROCEDURE sp_my_leaves(IN p_emp INT)
  SELECT l.leave_id, t.type_name, l.start_date, l.end_date, l.status
  FROM leave_request l JOIN leave_type t ON t.leave_type_id = l.leave_type_id
  WHERE l.emp_id = p_emp ORDER BY l.start_date DESC$$
DELIMITER ;

CREATE ROLE IF NOT EXISTS 'hr_role', 'emp_role';

-- HR/Admin: full access
GRANT ALL PRIVILEGES ON payroll_db.* TO 'hr_role';

-- Employee: koi table access nahi, sirf read-only procedures
GRANT EXECUTE ON PROCEDURE payroll_db.sp_get_login     TO 'emp_role';
GRANT EXECUTE ON PROCEDURE payroll_db.sp_my_attendance TO 'emp_role';
GRANT EXECUTE ON PROCEDURE payroll_db.sp_my_payslip    TO 'emp_role';
GRANT EXECUTE ON PROCEDURE payroll_db.sp_my_leaves     TO 'emp_role';

CREATE USER IF NOT EXISTS 'app_hr'@'localhost'  IDENTIFIED BY 'Hr@Strong#123';
CREATE USER IF NOT EXISTS 'app_emp'@'localhost' IDENTIFIED BY 'Emp@Strong#123';
GRANT 'hr_role'  TO 'app_hr'@'localhost';
GRANT 'emp_role' TO 'app_emp'@'localhost';
SET DEFAULT ROLE ALL TO 'app_hr'@'localhost', 'app_emp'@'localhost';

SELECT 'Security setup done' AS result;
