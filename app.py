from functools import wraps
from flask import Flask, render_template, request, session, redirect, url_for, flash, abort
from werkzeug.security import check_password_hash, generate_password_hash
import mysql.connector
from db import call, query, execute, conn

app = Flask(__name__)
app.secret_key = "change-this-secret-key"


# ---------- helpers ----------
def login_required(f):
    @wraps(f)
    def w(*a, **k):
        if "emp_id" not in session:
            return redirect(url_for("login"))
        return f(*a, **k)
    return w


def hr_required(f):
    @wraps(f)
    def w(*a, **k):
        if session.get("role") != "HR_ADMIN":
            abort(403)
        return f(*a, **k)
    return login_required(w)


def period():
    try:
        return int(request.args.get("month", 10)), int(request.args.get("year", 2026))
    except ValueError:
        return 10, 2026


def show(title, rows=None, fields=None, action=None, filters=None, button="Submit"):
    return render_template("page.html", title=title, rows=rows, fields=fields,
                           action=action, filters=filters, button=button)


@app.errorhandler(403)
def forbidden(_):
    return show("403 - Access denied (sirf HR/Admin ke liye)"), 403


# ---------- auth ----------
@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        try:
            r = call("EMPLOYEE", "sp_get_login", (request.form["username"],))
        except mysql.connector.Error as e:
            flash(e.msg)
            return render_template("login.html")
        if r and check_password_hash(r[0]["password_hash"], request.form["password"]):
            session.update(emp_id=r[0]["emp_id"], role=r[0]["role"], name=r[0]["full_name"])
            return redirect(url_for("home"))
        flash("Invalid username or password")
    return render_template("login.html")


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


@app.route("/")
@login_required
def home():
    return redirect(url_for("hr_employees" if session["role"] == "HR_ADMIN" else "my_attendance"))


# ---------- HR / ADMIN ----------
@app.route("/hr/employees")
@hr_required
def hr_employees():
    rows = query("HR_ADMIN", """SELECT e.emp_id, CONCAT(e.first_name,' ',e.last_name) AS name, e.email,
                 e.designation, d.dept_name, e.status
                 FROM employee e JOIN department d ON d.dept_id = e.dept_id ORDER BY e.emp_id""")
    return show("Employees", rows=rows)


EMP_FIELDS = [("first_name", "First name", "text"), ("last_name", "Last name", "text"),
              ("email", "Email", "email"), ("hire_date", "Hire date", "date"),
              ("designation", "Designation", "text"), ("dept_id", "Dept ID (1-5)", "number"),
              ("shift_id", "Shift ID (1-2)", "number"), ("basic", "Basic salary", "number"),
              ("hra", "HRA", "number"), ("allowances", "Allowances", "number"),
              ("username", "Login username", "text"), ("password", "Login password", "password")]


@app.route("/hr/employees/add", methods=["GET", "POST"])
@hr_required
def hr_add_employee():
    if request.method == "POST":
        f = request.form
        cn = conn("HR_ADMIN")
        cur = cn.cursor()
        try:  # 3 inserts = ek transaction (sab ya kuch nahi)
            cur.execute("""INSERT INTO employee (first_name,last_name,email,hire_date,designation,dept_id,shift_id)
                           VALUES (%s,%s,%s,%s,%s,%s,%s)""",
                        (f["first_name"], f["last_name"], f["email"], f["hire_date"],
                         f["designation"], f["dept_id"], f["shift_id"]))
            eid = cur.lastrowid
            cur.execute("""INSERT INTO salary_structure (emp_id,basic,hra,allowances,effective_from)
                           VALUES (%s,%s,%s,%s,%s)""",
                        (eid, f["basic"], f["hra"], f["allowances"], f["hire_date"]))
            cur.execute("INSERT INTO app_user (emp_id,username,password_hash,role) VALUES (%s,%s,%s,'EMPLOYEE')",
                        (eid, f["username"], generate_password_hash(f["password"])))
            cn.commit()
            flash(f"Employee {eid} added")
        except mysql.connector.Error as e:
            cn.rollback()
            flash(f"Rolled back: {e.msg}")
        finally:
            cur.close()
            cn.close()
    return show("Add employee", fields=EMP_FIELDS, action=url_for("hr_add_employee"), button="Add")


@app.route("/hr/attendance", methods=["GET", "POST"])
@hr_required
def hr_attendance():
    if request.method == "POST":
        f = request.form
        try:
            execute("HR_ADMIN", """INSERT INTO attendance (emp_id,att_date,check_in,check_out,status)
                                   VALUES (%s,%s,NULLIF(%s,''),NULLIF(%s,''),%s)""",
                    (f["emp_id"], f["att_date"], f["check_in"], f["check_out"], f["status"]))
            flash("Attendance saved")
        except mysql.connector.Error as e:
            flash(f"Rejected: {e.msg}")
    fields = [("emp_id", "Employee ID", "number"), ("att_date", "Date", "date"),
              ("check_in", "Check-in HH:MM:SS (khaali chhod sakte ho)", "text"),
              ("check_out", "Check-out HH:MM:SS", "text"),
              ("status", "Status: PRESENT / ABSENT / HALF_DAY / ON_LEAVE", "text")]
    return show("Mark attendance", fields=fields, action=url_for("hr_attendance"), button="Save")


@app.route("/hr/leaves", methods=["GET", "POST"])
@hr_required
def hr_leaves():
    if request.method == "POST":
        try:
            execute("HR_ADMIN", "UPDATE leave_request SET status=%s, approved_by=%s WHERE leave_id=%s",
                    (request.form["decision"], session["emp_id"], request.form["leave_id"]))
            flash("Leave updated")
        except mysql.connector.Error as e:
            flash(f"Rejected: {e.msg}")
    rows = query("HR_ADMIN", """SELECT l.leave_id, l.emp_id, CONCAT(e.first_name,' ',e.last_name) AS employee,
                 t.type_name, l.start_date, l.end_date, l.status
                 FROM leave_request l JOIN employee e ON e.emp_id = l.emp_id
                 JOIN leave_type t ON t.leave_type_id = l.leave_type_id ORDER BY l.leave_id""")
    fields = [("leave_id", "Leave ID", "number"), ("decision", "APPROVED ya REJECTED", "text")]
    return show("Leave requests", rows=rows, fields=fields, action=url_for("hr_leaves"), button="Update")


@app.route("/hr/payroll/run", methods=["GET", "POST"])
@hr_required
def hr_payroll_run():
    rows = None
    if request.method == "POST":
        try:
            rows = call("HR_ADMIN", "sp_run_payroll", (int(request.form["month"]), int(request.form["year"])))
            flash("Payroll run complete (jo pehle se bana tha wo skip hota hai)")
        except mysql.connector.Error as e:
            flash(f"Error: {e.msg}")
    fields = [("month", "Month (1-12)", "number"), ("year", "Year", "number")]
    return show("Generate payroll for all employees", rows=rows, fields=fields,
                action=url_for("hr_payroll_run"), button="Generate")


@app.route("/hr/payroll/finalize", methods=["GET", "POST"])
@hr_required
def hr_payroll_finalize():
    if request.method == "POST":
        try:
            call("HR_ADMIN", "sp_mark_paid", (int(request.form["month"]), int(request.form["year"])))
            flash("Payroll marked PAID")
        except mysql.connector.Error as e:
            flash(f"Rolled back: {e.msg}")
    fields = [("month", "Month (1-12)", "number"), ("year", "Year", "number")]
    return show("Finalize payroll (DRAFT -> PAID)", fields=fields,
                action=url_for("hr_payroll_finalize"), button="Finalize")


@app.route("/hr/reports/attendance")
@hr_required
def rpt_attendance():
    m, y = period()
    rows = call("HR_ADMIN", "sp_rpt_attendance_summary", (m, y))
    return show("Monthly attendance summary", rows=rows, filters=[("month", "Month", m), ("year", "Year", y)])


@app.route("/hr/reports/salary")
@hr_required
def rpt_salary():
    m, y = period()
    emp = int(request.args.get("emp_id", 3))
    rows = call("HR_ADMIN", "sp_rpt_salary_slip", (emp, m, y))
    return show("Salary slip", rows=rows,
                filters=[("emp_id", "Employee ID", emp), ("month", "Month", m), ("year", "Year", y)])


@app.route("/hr/reports/late")
@hr_required
def rpt_late():
    m, y = period()
    rows = call("HR_ADMIN", "sp_rpt_late_marks", (m, y))
    return show("Late marks report", rows=rows, filters=[("month", "Month", m), ("year", "Year", y)])


# ---------- EMPLOYEE (sirf apna data: emp_id hamesha session se aata hai, URL se kabhi nahi) ----------
@app.route("/me/attendance")
@login_required
def my_attendance():
    m, y = period()
    rows = call("EMPLOYEE", "sp_my_attendance", (session["emp_id"], m, y))
    return show("My attendance", rows=rows, filters=[("month", "Month", m), ("year", "Year", y)])


@app.route("/me/payslip")
@login_required
def my_payslip():
    m, y = period()
    rows = call("EMPLOYEE", "sp_my_payslip", (session["emp_id"], m, y))
    return show("My salary slip", rows=rows, filters=[("month", "Month", m), ("year", "Year", y)])


@app.route("/me/leaves")
@login_required
def my_leaves():
    rows = call("EMPLOYEE", "sp_my_leaves", (session["emp_id"],))
    return show("My leaves", rows=rows)


if __name__ == "__main__":
    app.run(debug=True)
