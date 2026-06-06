
# Make as parameter wise linter workable

- Our Rules
```
  file_length_rule.dart       file_length
    method_length_rule.dart     method_length + widget_method_length
    dispose_rule.dart           missing_dispose
    memory_leak_rule.dart       memory_leak
    unsafe_code_rule.dart       unsafe_code
```

/brainstroming can make our like parameter wise like analysis server which paramert add then it will work like on flutter project analysi.yaml like

```yaml
#our custome rules 
rulse: 
    -  method_length
        - 500
```

etc if do then make this linter like this 