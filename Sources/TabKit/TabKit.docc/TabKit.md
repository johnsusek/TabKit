# ``TabKit``

An AppKit tab strip for editors.

## Overview

``TabStrip`` draws a ``TabGroup``, the open tabs and the selected one. It leaves the group alone: each click, drag or menu pick arrives as a ``TabAction`` in ``TabStrip/onAction``, and the host updates `group`, usually with ``TabGroup/apply(_:)``.

## Topics

### Essentials

- ``TabStrip``
- ``TabGroup``
- ``TabAction``

### Tabs

- ``TabItem``
- ``TabButton``
