-- Starts, run minutes and last start time of ONE pump today, from dbo.PumpEvents
-- Called by archestra-scripts/03_ReadPumpStats.txt (ExecuteReader, one row, 3 columns)
USE TrainingDB;
GO
CREATE OR ALTER PROCEDURE dbo.GetPumpStatsToday
    @Pump NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today DATETIME2(0) = CAST(CAST(GETDATE() AS date) AS DATETIME2(0));

    WITH e AS (
        SELECT EventType, EventTime,
               LEAD(EventTime) OVER (ORDER BY EventTime, Id) AS NextTime   -- time of the following event
        FROM dbo.PumpEvents
        WHERE PumpName = @Pump AND EventTime >= @Today
    )
    SELECT
        CAST(ISNULL(SUM(CASE WHEN EventType = 'START' THEN 1 ELSE 0 END), 0) AS INT) AS Starts,
        CAST(ISNULL(SUM(CASE WHEN EventType = 'START'                                   -- START -> next event
                             THEN DATEDIFF(SECOND, EventTime, ISNULL(NextTime, SYSDATETIME())) -- still running -> now
                             ELSE 0 END), 0) / 60.0 AS FLOAT) AS RunMinutes,
        ISNULL(CONVERT(NVARCHAR(8), MAX(CASE WHEN EventType = 'START' THEN EventTime END), 108), N'-') AS LastStart
    FROM e;      -- ISNULLs: never return NULL to the script
END
GO
