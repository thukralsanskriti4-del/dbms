USE payroll_db;
DELIMITER $$

DROP PROCEDURE IF EXISTS sp_rpt_attendance_summary$$
CREATE PROCEDURE sp_rpt_attendance_summary(IN p_month INT, IN p_year INT)
BEGIN
  DECLARE v_start DATE DEFAULT MAKEDATE(p_year,1) + INTERVAL (p_month-1) MONTH;
  SELECT e.emp_id, CONCAT(e.first_name,' ',e.last_name) AS employee, d.dept_name,
         SUM(a.status='PRESENT')  AS present_days,
         SUM(a.status='HALF_DAY') AS half_days,
         SUM(a.status='ABSENT')   AS absent_days,
         SUM(a.status='ON_LEAVE') AS leave_days,
         SUM(a.status='PRESENT') + 0.5*SUM(a.status='HALF_DAY') AS effective_days
  FROM employee e
  JOIN department d ON d.dept_id = e.dept_id
  LEFT JOIN attendance a ON a.emp_id = e.emp_id
                        AND a.att_date BETWEEN v_start AND LAST_DAY(v_start)
  GROUP BY e.emp_id, employee, d.dept_name
  ORDER BY e.emp_id;
END$$

DROP PROCEDURE IF EXISTS sp_rpt_salary_slip$$
CREATE PROCEDURE sp_rpt_salary_slip(IN p_emp INT, IN p_month INT, IN p_year INT)
BEGIN
  SELECT p.payroll_id, e.emp_id, CONCAT(e.first_name,' ',e.last_name) AS employee,
         e.designation, d.dept_name, p.pay_month, p.pay_year,
         s.basic, s.hra, s.allowances,
         p.working_days, p.days_present, p.paid_leave_days, p.lop_days,
         p.gross_pay, p.tax_deducted, p.net_pay, p.status
  FROM payroll p
  JOIN employee e ON e.emp_id = p.emp_id
  JOIN department d ON d.dept_id = e.dept_id
  JOIN salary_structure s ON s.salary_id = p.salary_id
  WHERE p.emp_id = p_emp AND p.pay_month = p_month AND p.pay_year = p_year;
END$$

DROP PROCEDURE IF EXISTS sp_rpt_late_marks$$
CREATE PROCEDURE sp_rpt_late_marks(IN p_month INT, IN p_year INT)
BEGIN
  DECLARE v_start DATE DEFAULT MAKEDATE(p_year,1) + INTERVAL (p_month-1) MONTH;
  SELECT e.emp_id, CONCAT(e.first_name,' ',e.last_name) AS employee, a.att_date,
         sh.start_time AS shift_start, a.check_in,
         (TIME_TO_SEC(a.check_in) - TIME_TO_SEC(sh.start_time)) DIV 60 AS minutes_late
  FROM attendance a
  JOIN employee e ON e.emp_id = a.emp_id
  JOIN shift sh ON sh.shift_id = e.shift_id
  WHERE a.att_date BETWEEN v_start AND LAST_DAY(v_start)
    AND a.status IN ('PRESENT','HALF_DAY')
    AND a.check_in > ADDTIME(sh.start_time, SEC_TO_TIME(sh.grace_minutes * 60))
  ORDER BY e.emp_id, a.att_date;
END$$

DELIMITER ;
