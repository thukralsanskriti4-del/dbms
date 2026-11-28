CREATE DATABASE IF NOT EXISTS payroll_db;
USE payroll_db;

CREATE TABLE department (
  dept_id INT AUTO_INCREMENT PRIMARY KEY,
  dept_name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE shift (
  shift_id INT AUTO_INCREMENT PRIMARY KEY,
  shift_name VARCHAR(30) NOT NULL,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  grace_minutes INT NOT NULL DEFAULT 10
);

CREATE TABLE employee (
  emp_id INT AUTO_INCREMENT PRIMARY KEY,
  first_name VARCHAR(50) NOT NULL,
  last_name VARCHAR(50),
  email VARCHAR(100) NOT NULL UNIQUE,
  phone VARCHAR(15),
  hire_date DATE NOT NULL,
  designation VARCHAR(50),
  status ENUM('ACTIVE','INACTIVE') NOT NULL DEFAULT 'ACTIVE',
  dept_id INT NOT NULL,
  shift_id INT NOT NULL,
  manager_id INT NULL,
  FOREIGN KEY (dept_id) REFERENCES department(dept_id),
  FOREIGN KEY (shift_id) REFERENCES shift(shift_id),
  FOREIGN KEY (manager_id) REFERENCES employee(emp_id)
);

CREATE TABLE attendance (
  att_id INT AUTO_INCREMENT PRIMARY KEY,
  emp_id INT NOT NULL,
  att_date DATE NOT NULL,
  check_in TIME,
  check_out TIME,
  status ENUM('PRESENT','ABSENT','HALF_DAY','ON_LEAVE') NOT NULL,
  UNIQUE (emp_id, att_date),
  FOREIGN KEY (emp_id) REFERENCES employee(emp_id)
);

CREATE TABLE leave_type (
  leave_type_id INT AUTO_INCREMENT PRIMARY KEY,
  type_name VARCHAR(30) NOT NULL UNIQUE,
  annual_quota INT NOT NULL,
  is_paid BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE leave_request (
  leave_id INT AUTO_INCREMENT PRIMARY KEY,
  emp_id INT NOT NULL,
  leave_type_id INT NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  status ENUM('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'PENDING',
  applied_on DATE NOT NULL,
  approved_by INT NULL,
  CHECK (end_date >= start_date),
  FOREIGN KEY (emp_id) REFERENCES employee(emp_id),
  FOREIGN KEY (leave_type_id) REFERENCES leave_type(leave_type_id),
  FOREIGN KEY (approved_by) REFERENCES employee(emp_id)
);

CREATE TABLE salary_structure (
  salary_id INT AUTO_INCREMENT PRIMARY KEY,
  emp_id INT NOT NULL,
  basic DECIMAL(10,2) NOT NULL,
  hra DECIMAL(10,2) NOT NULL DEFAULT 0,
  allowances DECIMAL(10,2) NOT NULL DEFAULT 0,
  effective_from DATE NOT NULL,
  effective_to DATE NULL,
  CHECK (basic > 0),
  CHECK (hra >= 0 AND allowances >= 0),
  FOREIGN KEY (emp_id) REFERENCES employee(emp_id)
);

CREATE TABLE tax_slab (
  slab_id INT AUTO_INCREMENT PRIMARY KEY,
  min_income DECIMAL(12,2) NOT NULL,
  max_income DECIMAL(12,2) NULL,
  rate_percent DECIMAL(5,2) NOT NULL
);

CREATE TABLE holiday (
  holiday_date DATE PRIMARY KEY,
  holiday_name VARCHAR(60) NOT NULL
);

CREATE TABLE payroll (
  payroll_id INT AUTO_INCREMENT PRIMARY KEY,
  emp_id INT NOT NULL,
  salary_id INT NOT NULL,
  pay_month TINYINT NOT NULL,
  pay_year SMALLINT NOT NULL,
  working_days INT NOT NULL,
  days_present DECIMAL(4,1) NOT NULL,
  paid_leave_days INT NOT NULL DEFAULT 0,
  lop_days DECIMAL(4,1) NOT NULL DEFAULT 0,
  gross_pay DECIMAL(10,2) NOT NULL,
  tax_deducted DECIMAL(10,2) NOT NULL,
  net_pay DECIMAL(10,2) NOT NULL,
  status ENUM('DRAFT','PAID') NOT NULL DEFAULT 'DRAFT',
  generated_on DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (pay_month BETWEEN 1 AND 12),
  UNIQUE (emp_id, pay_month, pay_year),
  FOREIGN KEY (emp_id) REFERENCES employee(emp_id),
  FOREIGN KEY (salary_id) REFERENCES salary_structure(salary_id)
);

CREATE TABLE app_user (
  user_id INT AUTO_INCREMENT PRIMARY KEY,
  emp_id INT NOT NULL UNIQUE,
  username VARCHAR(50) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  role ENUM('HR_ADMIN','EMPLOYEE') NOT NULL,
  FOREIGN KEY (emp_id) REFERENCES employee(emp_id)
);
