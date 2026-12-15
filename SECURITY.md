# Security

## Sensitive data

- Connect using the Power BI credential dialog; do not hard-code credentials in
  the connector source or scripts.
- ODBC Driver Manager traces can contain SQL text, metadata, and connection
  values. Treat `flex-odbc-dm-trace-*.log` and
  `build\traces\power-bi-*.log` as sensitive. Delete or archive them when they
  are no longer needed.

## Reporting

If you find a security issue, contact the repository maintainers privately
rather than opening a public issue with exploit details.
