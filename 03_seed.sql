USE payroll_db;

INSERT INTO department (dept_name) VALUES ('HR'),('Engineering'),('QA'),('Design'),('Support');
INSERT INTO shift (shift_name, start_time, end_time, grace_minutes) VALUES
  ('General','09:30:00','18:30:00',15), ('Early','08:00:00','17:00:00',10);
INSERT INTO leave_type (type_name, annual_quota, is_paid) VALUES
  ('Casual',12,1), ('Sick',10,1), ('Unpaid',0,0);

INSERT INTO tax_slab (min_income, max_income, rate_percent) VALUES
  (0,       300000,  0),
  (300000,  700000,  5),
  (700000,  1000000, 10),
  (1000000, 1200000, 15),
  (1200000, 1500000, 20),
  (1500000, NULL,    30);

INSERT INTO holiday VALUES
  ('2026-08-28','Raksha Bandhan'), ('2026-09-14','Ganesh Chaturthi'),
  ('2026-10-02','Gandhi Jayanti'), ('2026-10-20','Dussehra');

INSERT INTO employee (first_name,last_name,email,hire_date,designation,dept_id,shift_id,manager_id) VALUES
 ('Anita','Sharma','anita@techvista.example','2024-01-15','HR Manager',1,1,NULL),
 ('Rohit','Verma','rohit@techvista.example','2023-06-01','Engineering Manager',2,1,NULL),
 ('Priya','Singh','priya@techvista.example','2024-03-10','Senior Developer',2,1,2),
 ('Aman','Gupta','aman@techvista.example','2025-01-20','Developer',2,1,2),
 ('Neha','Joshi','neha@techvista.example','2025-02-03','QA Engineer',3,1,2),
 ('Karan','Mehta','karan@techvista.example','2024-09-09','DevOps Engineer',2,2,2),
 ('Sneha','Rao','sneha@techvista.example','2025-04-14','UI/UX Designer',4,1,2),
 ('Vikram','Das','vikram@techvista.example','2025-06-01','Support Engineer',5,2,2),
 ('Pooja','Nair','pooja@techvista.example','2024-11-25','Business Analyst',2,1,2),
 ('Rahul','Khanna','rahul@techvista.example','2025-07-07','Developer',2,1,2);

INSERT INTO salary_structure (emp_id,basic,hra,allowances,effective_from) VALUES
 (1,75000,30000,10000,'2024-01-15'), (2,120000,48000,15000,'2023-06-01'),
 (3,90000,36000,10000,'2024-03-10'), (4,60000,24000,8000,'2025-01-20'),
 (5,50000,20000,6000,'2025-02-03'),  (6,70000,28000,8000,'2024-09-09'),
 (7,55000,22000,6000,'2025-04-14'),  (8,45000,18000,5000,'2025-06-01'),
 (9,65000,26000,8000,'2024-11-25'),  (10,58000,23200,7000,'2025-07-07');

CALL sp_revise_salary(8, 52000, 20800, 6000, '2026-10-01');

INSERT INTO leave_request (emp_id,leave_type_id,start_date,end_date,status,applied_on,approved_by) VALUES
 (3,1,'2026-08-12','2026-08-13','APPROVED','2026-08-05',2),
 (4,2,'2026-09-08','2026-09-10','APPROVED','2026-09-08',2),
 (5,1,'2026-10-05','2026-10-06','APPROVED','2026-09-28',2),
 (7,3,'2026-09-21','2026-09-23','APPROVED','2026-09-15',2),
 (9,2,'2026-10-14','2026-10-15','REJECTED','2026-10-13',2),
 (10,1,'2026-12-01','2026-12-02','PENDING','2026-11-25',NULL);

INSERT INTO attendance (emp_id, att_date, check_in, check_out, status)
WITH RECURSIVE cal(d) AS (
  SELECT DATE('2026-08-01') UNION ALL SELECT d + INTERVAL 1 DAY FROM cal WHERE d < '2026-10-31'
)
SELECT /*+ NO_MERGE(x) */ x.emp_id, x.d,
  CASE x.st WHEN 'PRESENT'  THEN ADDTIME(x.start_time, SEC_TO_TIME(x.r2 * 60))
            WHEN 'HALF_DAY' THEN ADDTIME(x.start_time, SEC_TO_TIME(x.r2 * 60)) END,
  CASE x.st WHEN 'PRESENT'  THEN ADDTIME(x.end_time,   SEC_TO_TIME(x.r3 * 60))
            WHEN 'HALF_DAY' THEN ADDTIME(x.start_time, '04:30:00') END,
  x.st
FROM (
  SELECT e.emp_id, c.d, s.start_time, s.end_time,
         FLOOR(RAND()*45) - 5 AS r2, FLOOR(RAND()*45) AS r3,
         CASE
           WHEN EXISTS (SELECT 1 FROM leave_request l WHERE l.emp_id = e.emp_id AND l.status = 'APPROVED'
                          AND c.d BETWEEN l.start_date AND l.end_date) THEN 'ON_LEAVE'
           WHEN RAND() < 0.04 THEN 'ABSENT'
           WHEN RAND() < 0.04 THEN 'HALF_DAY'
           ELSE 'PRESENT'
         END AS st
  FROM employee e
  JOIN shift s ON s.shift_id = e.shift_id
  JOIN cal c ON c.d >= e.hire_date
  WHERE WEEKDAY(c.d) < 5 AND c.d NOT IN (SELECT holiday_date FROM holiday)
) x;

CALL sp_run_payroll(8, 2026);
CALL sp_run_payroll(9, 2026);
CALL sp_run_payroll(10, 2026);
