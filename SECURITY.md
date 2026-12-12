# Security

## Sensitive data

- Connect using the Power BI credential dialog; do not hard-code credentials in
  the connector source or scripts.
- ODBC Driver Manager traces can contain SQL text, metadata, and connection
  values. Treat `flex-odbc-dm-trace-*.log` and the analyzer reports as sensitive.
  Delete or archive them when they are no longer needed.
- `Test-TraceConnection.ps1` reads the SQL Server password from
  `MSSQL_SA_PASSWORD` (user environment or the local container) and uses a
  temporary PQTest credential cache. It does not print the password.

## Reporting

If you find a security issue, contact the repository maintainers privately
rather than opening a public issue with exploit details.
