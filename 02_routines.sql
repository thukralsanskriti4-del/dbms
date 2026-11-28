USE payroll_db;
DELIMITER $$

DROP PROCEDURE IF EXISTS sp_chk_attendance$$
CREATE PROCEDURE sp_chk_attendance(IN p_emp INT, IN p_date DATE, IN p_in TIME, IN p_out TIME, IN p_status VARCHAR(10))
BEGIN
  IF p_date > CURDATE() THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot mark attendance for a future date';
  END IF;
  IF p_in IS NOT NULL AND p_out IS NOT NULL AND p_out <= p_in THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Check-out must be after check-in';
  END IF;
  IF p_status IN ('PRESENT','HALF_DAY') AND p_in IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Check-in time required for PRESENT/HALF_DAY';
  END IF;
  IF p_status IN ('ABSENT','ON_LEAVE') AND p_in IS NOT NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ABSENT/ON_LEAVE cannot have check-in time';
  END IF;
  IF p_status <> 'ON_LEAVE' AND EXISTS (
      SELECT 1 FROM leave_request
      WHERE emp_id = p_emp AND status = 'APPROVED' AND p_date BETWEEN start_date AND end_date) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee is on approved leave for this date';
  END IF;
END$$

DROP PROCEDURE IF EXISTS sp_chk_leave$$
CREATE PROCEDURE sp_chk_leave(IN p_id INT, IN p_emp INT, IN p_start DATE, IN p_end DATE, IN p_status VARCHAR(10), IN p_by INT)
BEGIN
  IF p_status = 'APPROVED' THEN
    IF p_by IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Approved leave needs approved_by';
    END IF;
    IF p_by = p_emp THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee cannot approve own leave';
    END IF;
    IF EXISTS (SELECT 1 FROM leave_request
               WHERE emp_id = p_emp AND status = 'APPROVED' AND leave_id <> p_id
                 AND p_start <= end_date AND p_end >= start_date) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Overlapping approved leave exists';
    END IF;
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_att_bi$$
CREATE TRIGGER trg_att_bi BEFORE INSERT ON attendance FOR EACH ROW
BEGIN
  CALL sp_chk_attendance(NEW.emp_id, NEW.att_date, NEW.check_in, NEW.check_out, NEW.status);
END$$

DROP TRIGGER IF EXISTS trg_att_bu$$
CREATE TRIGGER trg_att_bu BEFORE UPDATE ON attendance FOR EACH ROW
BEGIN
  CALL sp_chk_attendance(NEW.emp_id, NEW.att_date, NEW.check_in, NEW.check_out, NEW.status);
END$$

DROP TRIGGER IF EXISTS trg_leave_bi$$
CREATE TRIGGER trg_leave_bi BEFORE INSERT ON leave_request FOR EACH ROW
BEGIN
  CALL sp_chk_leave(0, NEW.emp_id, NEW.start_date, NEW.end_date, NEW.status, NEW.approved_by);
END$$

DROP TRIGGER IF EXISTS trg_leave_bu$$
CREATE TRIGGER trg_leave_bu BEFORE UPDATE ON leave_request FOR EACH ROW
BEGIN
  CALL sp_chk_leave(NEW.leave_id, NEW.emp_id, NEW.start_date, NEW.end_date, NEW.status, NEW.approved_by);
END$$

DROP TRIGGER IF EXISTS trg_payroll_bu$$
CREATE TRIGGER trg_payroll_bu BEFORE UPDATE ON payroll FOR EACH ROW
BEGIN
  IF OLD.status = 'PAID' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PAID payroll is immutable';
  END IF;
END$$

DROP FUNCTION IF EXISTS fn_working_days$$
CREATE FUNCTION fn_working_days(p_month INT, p_year INT) RETURNS INT
READS SQL DATA
BEGIN
  DECLARE d DATE DEFAULT STR_TO_DATE(CONCAT(p_year,'-',p_month,'-01'), '%Y-%m-%d');
  DECLARE last_d DATE DEFAULT LAST_DAY(d);
  DECLARE cnt INT DEFAULT 0;
  WHILE d <= last_d DO
    IF WEEKDAY(d) < 5 AND NOT EXISTS (SELECT 1 FROM holiday WHERE holiday_date = d) THEN
      SET cnt = cnt + 1;
    END IF;
    SET d = d + INTERVAL 1 DAY;
  END WHILE;
  RETURN cnt;
END$$

DROP FUNCTION IF EXISTS fn_calc_tax$$
CREATE FUNCTION fn_calc_tax(p_annual DECIMAL(12,2)) RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
  DECLARE t DECIMAL(12,2);
  IF p_annual IS NULL OR p_annual < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Income cannot be negative';
  END IF;
  SELECT IFNULL(SUM(GREATEST(0, LEAST(p_annual, IFNULL(max_income, p_annual)) - min_income)
                    * rate_percent / 100), 0)
    INTO t FROM tax_slab;
  RETURN ROUND(t, 2);
END$$

DROP PROCEDURE IF EXISTS sp_generate_payroll$$
CREATE PROCEDURE sp_generate_payroll(IN p_emp INT, IN p_month INT, IN p_year INT)
BEGIN
  DECLARE v_sal INT;
  DECLARE v_basic, v_hra, v_allow, v_full, v_gross, v_tax DECIMAL(10,2);
  DECLARE v_wd, v_pl INT;
  DECLARE v_present, v_lop DECIMAL(4,1);
  DECLARE v_start, v_end DATE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET v_start = MAKEDATE(p_year, 1) + INTERVAL (p_month - 1) MONTH;
  SET v_end   = LAST_DAY(v_start);

  START TRANSACTION;

  IF EXISTS (SELECT 1 FROM payroll WHERE emp_id = p_emp AND pay_month = p_month AND pay_year = p_year) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payroll already generated for this month';
  END IF;

  SET v_sal = (SELECT salary_id FROM salary_structure
               WHERE emp_id = p_emp AND effective_from <= v_end
                 AND (effective_to IS NULL OR effective_to >= v_start)
               ORDER BY effective_from DESC LIMIT 1);
  IF v_sal IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No salary structure found for employee';
  END IF;
  SELECT basic, hra, allowances INTO v_basic, v_hra, v_allow
    FROM salary_structure WHERE salary_id = v_sal;

  SET v_wd = fn_working_days(p_month, p_year);
  IF v_wd = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No working days in this month';
  END IF;

  SELECT IFNULL(SUM(CASE status WHEN 'PRESENT' THEN 1 WHEN 'HALF_DAY' THEN 0.5 ELSE 0 END), 0)
    INTO v_present FROM attendance
   WHERE emp_id = p_emp AND att_date BETWEEN v_start AND v_end;

  SELECT COUNT(*) INTO v_pl
    FROM attendance a
    JOIN leave_request l ON l.emp_id = a.emp_id AND l.status = 'APPROVED'
                        AND a.att_date BETWEEN l.start_date AND l.end_date
    JOIN leave_type t ON t.leave_type_id = l.leave_type_id AND t.is_paid = 1
   WHERE a.emp_id = p_emp AND a.status = 'ON_LEAVE' AND a.att_date BETWEEN v_start AND v_end;

  SET v_lop   = GREATEST(0, v_wd - v_present - v_pl);
  SET v_full  = v_basic + v_hra + v_allow;
  SET v_gross = ROUND(v_full * (v_wd - v_lop) / v_wd, 2);
  SET v_tax   = LEAST(v_gross, ROUND(fn_calc_tax(v_full * 12) / 12, 2));

  INSERT INTO payroll (emp_id, salary_id, pay_month, pay_year, working_days, days_present,
                       paid_leave_days, lop_days, gross_pay, tax_deducted, net_pay)
  VALUES (p_emp, v_sal, p_month, p_year, v_wd, v_present, v_pl, v_lop, v_gross, v_tax, v_gross - v_tax);

  COMMIT;
END$$

DROP PROCEDURE IF EXISTS sp_run_payroll$$
CREATE PROCEDURE sp_run_payroll(IN p_month INT, IN p_year INT)
BEGIN
  DECLARE done INT DEFAULT 0;
  DECLARE e INT;
  DECLARE skipped INT DEFAULT 0;
  DECLARE cur CURSOR FOR SELECT emp_id FROM employee WHERE status = 'ACTIVE';
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
  OPEN cur;
  lp: LOOP
    FETCH cur INTO e;
    IF done = 1 THEN LEAVE lp; END IF;
    BEGIN
      DECLARE CONTINUE HANDLER FOR SQLEXCEPTION SET skipped = skipped + 1;
      CALL sp_generate_payroll(e, p_month, p_year);
    END;
  END LOOP;
  CLOSE cur;
  SELECT (SELECT COUNT(*) FROM payroll WHERE pay_month = p_month AND pay_year = p_year) AS payroll_rows,
         skipped AS skipped_employees;
END$$

DROP PROCEDURE IF EXISTS sp_revise_salary$$
CREATE PROCEDURE sp_revise_salary(IN p_emp INT, IN p_basic DECIMAL(10,2), IN p_hra DECIMAL(10,2),
                                  IN p_allow DECIMAL(10,2), IN p_from DATE)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;
  START TRANSACTION;
  IF p_basic IS NULL OR p_basic <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Basic salary must be positive';
  END IF;
  IF EXISTS (SELECT 1 FROM salary_structure WHERE emp_id = p_emp AND effective_from >= p_from) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'effective_from must be after the latest existing revision';
  END IF;
  UPDATE salary_structure SET effective_to = p_from - INTERVAL 1 DAY
   WHERE emp_id = p_emp AND effective_to IS NULL;
  INSERT INTO salary_structure (emp_id, basic, hra, allowances, effective_from)
  VALUES (p_emp, p_basic, p_hra, p_allow, p_from);
  COMMIT;
END$$

DROP PROCEDURE IF EXISTS sp_mark_paid$$
CREATE PROCEDURE sp_mark_paid(IN p_month INT, IN p_year INT)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;
  START TRANSACTION;
  UPDATE payroll SET status = 'PAID'
   WHERE pay_month = p_month AND pay_year = p_year AND status = 'DRAFT';
  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No DRAFT payroll to finalize';
  END IF;
  COMMIT;
END$$

DELIMITER ;
