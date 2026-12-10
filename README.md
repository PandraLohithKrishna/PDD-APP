# BorderPass (B-Pass) - College Evaluation Guide

Welcome! This project consists of a unified Python Flask backend, a MySQL database, and a Web App.

## 1. Setup the Database (MySQL)
1. Open the **XAMPP Control Panel**.
2. Click **Start** for **MySQL**.
3. *(Optional)* If you want to view the database visually using `phpMyAdmin` (at `http://localhost/phpmyadmin/`), you must also click **Start** for **Apache**.
4. Open a terminal in the `backend` folder and run:
   ```bash
   pip install -r requirements.txt
   python init_db.py
   ```
   *This will automatically create the `borderpass_db` and set up all required tables.*

## 2. Run the Backend Server
1. In the same terminal (inside the `backend` folder), run:
   ```bash
   python app.py
   ```
2. The server should now be running on `http://0.0.0.0:5000`.
3. **Leave this terminal open!** The frontend needs this running to function.

## 3. Run the Web App
1. Open the `website` folder in VS Code.
2. Right-click on `login.html` and select **"Open with Live Server"**.
3. The web app is pre-configured to connect to `http://localhost:5000` out of the box, so it will work immediately.


