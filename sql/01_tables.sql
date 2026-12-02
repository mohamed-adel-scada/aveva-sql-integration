-- Training database and the two tables the ArchestrA scripts write to
IF DB_ID('TrainingDB') IS NULL CREATE DATABASE TrainingDB;
GO
USE TrainingDB;
GO
-- Every change of a value (script 01_LogToSql)
IF OBJECT_ID('dbo.ProductionLog') IS NULL
CREATE TABLE dbo.ProductionLog (
    Id       INT IDENTITY(1,1) PRIMARY KEY,
    TagName  NVARCHAR(100) NOT NULL,
    Value    FLOAT NULL,
    Quality  NVARCHAR(20)  NOT NULL DEFAULT 'Good',
    LogTime  DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME()
);
-- Pump START / STOP events (script 02_LogPumpEvent)
IF OBJECT_ID('dbo.PumpEvents') IS NULL
CREATE TABLE dbo.PumpEvents (
    Id        INT IDENTITY(1,1) PRIMARY KEY,
    PumpName  NVARCHAR(100) NOT NULL,
    EventType NVARCHAR(20)  NOT NULL,          -- 'START' / 'STOP'
    EventTime DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME()
);
GO
