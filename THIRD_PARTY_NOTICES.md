# Third-party notices

This project is licensed under the Apache License 2.0 (see
[LICENSE](LICENSE)). The third-party components below retain their original
licenses.

## Microsoft DataConnectors — SqlODBC sample

The connector in `src/FlexConnect.pq` is adapted from Microsoft's SqlODBC
sample:

- Source: https://github.com/microsoft/DataConnectors/tree/master/samples/ODBC/SqlODBC
- Copyright (c) Microsoft Corporation.
- Licensed under the MIT License.

The MIT License text applicable to Microsoft's sample:

```text
MIT License

Copyright (c) Microsoft Corporation.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## ODBC constants

`src/OdbcConstants.pqm` contains numeric constants and flag helpers derived
from the Microsoft ODBC headers and the DataConnectors sample. The same MIT
terms and Microsoft copyright notice above apply to that material.

## Icons and other files

The `FlexConnect*.png` icons, PowerShell scripts, documentation, and the minimal
`src/Diagnostics.pqm` were created for this project and are covered by the
repository's Apache License 2.0 (see [LICENSE](LICENSE)).
