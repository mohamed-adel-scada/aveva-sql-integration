# AVEVA System Platform ↔ SQL Server integration

Examples of reading and writing **Microsoft SQL Server** from **AVEVA System Platform (ArchestrA) QuickScript .NET**.
The examples use `System.Data.SqlClient`, and a shift report is computed from the **AVEVA Historian**.

Built and tested on a real System Platform galaxy, with SQL Server and AVEVA Historian on the same node.
Tag names in this repo are generic (`PUMP_01`, ...).

## Architecture

```mermaid
flowchart LR
    subgraph AS["AVEVA Application Server (AppEngine)"]
        P["Pump object<br/>RUNNING (Boolean)"]
        L["$PumpEventLogger<br/>02_LogPumpEvent"]
        S["03_ReadPumpStats<br/>(every 30 s)"]
        R["$ShiftReport<br/>04_RunShiftReport"]
    end
    subgraph SQL["SQL Server"]
        E[("TrainingDB<br/>dbo.PumpEvents")]
        SP1["dbo.GetPumpStatsToday"]
        SP2["dbo.GetShiftReport"]
        H[("Historian<br/>Runtime.dbo.History")]
    end
    P -- "DataChange" --> L
    L -- "INSERT START/STOP" --> E
    S -- "EXEC (ExecuteReader)" --> SP1 --> E
    R -- "EXEC (OnTrue button)" --> SP2 --> H
    P -- "historized (store-and-forward)" --> H
```

## What is in the repo

| File | What it shows |
|---|---|
| `archestra-scripts/01_LogToSql.txt` | Write one value to SQL on data change: `SqlConnection`, parameters, `ExecuteNonQuery`, `try/catch`. |
| `archestra-scripts/02_LogPumpEvent.txt` | Log pump START/STOP events. Skips the startup and Bad-quality values and repeated states, so no fake events after a deploy. |
| `archestra-scripts/03_ReadPumpStats.txt` | Periodic read with `ExecuteReader` from a stored procedure: starts today, run minutes, last start time. |
| `archestra-scripts/04_RunShiftReport.txt` | Button-triggered shift report (`OnTrue` + handshake reset). Fills UDA arrays from many rows using `while rdr.Read()`. |
| `sql/01_tables.sql` | `TrainingDB`, `dbo.ProductionLog`, `dbo.PumpEvents`. |
| `sql/02_GetPumpStatsToday.sql` | Run minutes from event pairs using `LEAD()`. A START that has no STOP yet counts until now. |
| `sql/03_GetShiftReport.sql` | Starts and run minutes per pump from the Historian: `Delta` retrieval, plus `ValueState` with `wwStateCalc = 'Total'`. |

## How to use

1. Run the files in `sql/` in order on the Galaxy / Historian SQL Server. Edit the pump list in `dbo.ReportPumps` to match your tags.
2. In the IDE, create the templates and UDAs listed at the top of each script, then paste the script into **Execute**.
3. Set the configuration values in the **IDE**, not in Object Viewer (for example `PumpName`, `HoursBack`). Then deploy.
4. The connection string uses `Integrated Security`. The AppEngine runs as the **ArchestrA network account**, so that account needs access to `TrainingDB`.
5. For the shift report, the `RUNNING` attributes must have **History** enabled, and **historian storage must be enabled on the engine**.

## Lessons learned

- **Copy galaxy values into `dim` variables before passing them to .NET.**
  `AddWithValue("@Val", me.Value)` fails with *"No mapping exists from object type ExternalReference..."*.
- **DataChange fires once at deploy/startup and on quality changes**, not only on real value changes.
  Without a `Ready` flag and `IsGood()` checks, every deploy logs a fake STOP.
- **Calculated UDAs start as *Initializing* after deploy.** Read them through `IsGood()` into `dim`s with safe defaults.
- **Scripts run inside the engine scan.** A slow SQL call blocks every object on that engine (scan overruns).
  - Periodic reads can be *asynchronous*.
  - Event logging should stay synchronous with a short `Connect Timeout`, because an async script skips triggers while the previous run is still busy.
- **An `OnTrue` trigger needs the script to reset the Boolean**, or the button only works once.
- **Validate only warns** when a script writes to a UDA name that does not exist. Check the spelling of array UDAs.
- **When SQL is down, the try/catch keeps the object alive, but the events are lost.**
  - After SQL comes back, the connection pool can still return the old *login failed* error for a short time.
  - The Historian keeps the data through store-and-forward. That is why the **report is computed from the Historian**, and the event table is only used as a live display.

## Known limitations

- The event table (`dbo.PumpEvents`) has no buffer, so events that happen while SQL is unreachable are lost. Use the Historian for anything that must be exact.
- `GetPumpStatsToday` counts a START that is still running until "now" and resets at midnight. A run that crosses midnight is split.
- The shift report returns at most 10 pumps, because the UDA arrays are size 10.
- `wwStateCalc = 'Count'` is not supported by every Historian version, so starts are counted from `Delta` rows (0→1 transitions with good quality).
- A pump with no good-quality data in the period shows `NO GOOD DATA`, not `0`.
