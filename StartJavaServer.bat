@echo off
setlocal
chcp 65001 >nul
echo ======================================================
echo   KHOI DONG JAVA VIDEO CALL SIGNALING SERVER (PORT 8080)
echo ======================================================

if not defined JAVA_HOME (
    if exist "C:\Users\thuyd\AppData\Local\Programs\android-studio\jbr\bin\java.exe" (
        set "JAVA_HOME=C:\Users\thuyd\AppData\Local\Programs\android-studio\jbr"
    ) else if exist "C:\Program Files\Apache NetBeans\jdk\bin\java.exe" (
        set "JAVA_HOME=C:\Program Files\Apache NetBeans\jdk"
    )
)

if defined JAVA_HOME (
    set "PATH=%JAVA_HOME%\bin;%PATH%"
)

set "MVN_CMD=mvn"
where mvn >nul 2>nul
if errorlevel 1 (
    if exist "%~dp0.run\apache-maven-3.9.11\bin\mvn.cmd" (
        set "MVN_CMD=%~dp0.run\apache-maven-3.9.11\bin\mvn.cmd"
    ) else if exist "C:\Program Files\Apache NetBeans\java\maven\bin\mvn.cmd" (
        set "MVN_CMD=C:\Program Files\Apache NetBeans\java\maven\bin\mvn.cmd"
    ) else (
        echo [LOI] Khong tim thay Maven (mvn). Hay cai Maven hoac Apache NetBeans.
        pause
        exit /b 1
    )
)

cd /d "%~dp0VideoCallServer"
call "%MVN_CMD%" spring-boot:run
if errorlevel 1 (
    echo [LOI] Server dung dot ngot. Kiem tra lai Java/Maven hoac cong 8080.
    pause
)
