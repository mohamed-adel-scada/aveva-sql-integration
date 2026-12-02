-- Shift report per pump, computed from the AVEVA HISTORIAN (Runtime.dbo.History), not from script tables:
-- the Historian keeps data (store-and-forward) even while this SQL database is down.
-- Called by archestra-scripts/04_RunShiftReport.txt
USE TrainingDB;
GO
-- Which pumps are in the report, and which Historian tag says "running" (Boolean)
IF OBJECT_ID('dbo.ReportPumps') IS NULL
    CREATE TABLE dbo.ReportPumps (PumpName NVARCHAR(100) PRIMARY KEY, TagName NVARCHAR(200) NOT NULL);
GO
-- Example rows - replace with your own tags
MERGE dbo.ReportPumps AS t
USING (VALUES ('PUMP_01', 'PUMP_01.RUNNING'),
              ('PUMP_02', 'PUMP_02.RUNNING'),
              ('PUMP_03', 'PUMP_03.RUNNING')) AS s (PumpName, TagName)
ON t.PumpName = s.PumpName
WHEN NOT MATCHED THEN INSERT (PumpName, TagName) VALUES (s.PumpName, s.TagName);
GO
CREATE OR ALTER PROCEDURE dbo.GetShiftReport
    @ShiftStart DATETIME2(0),
    @ShiftEnd   DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @result  TABLE (PumpName NVARCHAR(100), Starts INT, RunMinutes FLOAT, DataStatus NVARCHAR(20));
    DECLARE @changes TABLE (DateTime DATETIME2(3), Running INT);
    DECLARE @states  TABLE (State INT, StateTimeMs FLOAT);
    DECLARE @pump NVARCHAR(100), @tag NVARCHAR(200);

    DECLARE pumps CURSOR LOCAL FAST_FORWARD FOR SELECT PumpName, TagName FROM dbo.ReportPumps ORDER BY PumpName;
    OPEN pumps;
    FETCH NEXT FROM pumps INTO @pump, @tag;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        -- 1) every change of the tag during the shift, GOOD quality only
        DELETE FROM @changes;
        INSERT INTO @changes (DateTime, Running)
        SELECT DateTime, CONVERT(INT, vValue)
        FROM Runtime.dbo.History
        WHERE TagName = @tag AND wwRetrievalMode = 'Delta'
          AND DateTime >= @ShiftStart AND DateTime <= @ShiftEnd
          AND QualityDetail = 192;

        -- 2) total time in each state (0 = stopped, 1 = running)
        DELETE FROM @states;
        INSERT INTO @states (State, StateTimeMs)
        SELECT CONVERT(INT, vValue), StateTime
        FROM Runtime.dbo.History
        WHERE TagName = @tag AND wwRetrievalMode = 'ValueState' AND wwStateCalc = 'Total'
          AND wwCycleCount = 1 AND DateTime >= @ShiftStart AND DateTime <= @ShiftEnd
          AND vValue IS NOT NULL;

        INSERT INTO @result (PumpName, Starts, RunMinutes, DataStatus)
        SELECT @pump,
               -- a START = value is 1 and the previous GOOD value was 0
               -- (comms lost and restored while running is NOT a start)
               (SELECT COUNT(*) FROM (SELECT Running, LAG(Running) OVER (ORDER BY DateTime) AS Prev FROM @changes) x
                 WHERE x.Running = 1 AND x.Prev = 0),
               ROUND(ISNULL((SELECT SUM(StateTimeMs) FROM @states WHERE State = 1), 0) / 60000.0, 1),
               -- "0 starts" and "no data" are different things in a report
               CASE WHEN EXISTS (SELECT 1 FROM @changes) THEN N'OK' ELSE N'NO GOOD DATA' END;

        FETCH NEXT FROM pumps INTO @pump, @tag;
    END
    CLOSE pumps; DEALLOCATE pumps;

    SELECT PumpName, Starts, RunMinutes, DataStatus FROM @result ORDER BY PumpName;
END
GO
-- Example: today 00:00 until now
-- DECLARE @s DATETIME2(0) = CAST(CAST(GETDATE() AS date) AS DATETIME2(0)), @e DATETIME2(0) = SYSDATETIME();
-- EXEC dbo.GetShiftReport @ShiftStart = @s, @ShiftEnd = @e;
