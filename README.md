<!-- lab-dashboard:metadata-start -->

<!-- lab-dashboard:metadata-end -->

## Quick Tips

### Save Configurations

### Use Magic Variables

[List of currently supported cLab magic variables](https://containerlab.dev/manual/topo-def-file/?h=magic+#magic-variables)

### Use the `save` Command

Very handy [save](https://containerlab.dev/cmd/save/#save-command) command in cLab

```
containerlab save --copy startup-configs -t topology.clab.yml
```

Pairs well with magic variables

### Use the Publicly Available Ubuntu Lab Host

1. Includes `pingcheck.sh` IPv4/IPv6 unicast reachability testing
2. Includes the [mcast-tools]([pip install mcast-tools](https://pypi.org/project/mcast-tools/) package for IPv4/IPV6 multicast testing
3. Can use environment variables to pre-configure the host so that it comes up with the same config every time! :)

Example environment variables use in cLab file:
```
    Host1:
      kind: linux
      env:
        IPV4: 10.10.10.101/24
        IPV6: 2001:db8:10:10::101/64
        STATIC_ROUTE: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16
        GW: 10.10.10.1
        UPLINK_MAC: 00:01:01:00:00:01
        TMODE: lacp
```

> [!TIP]
> Tip Example!
>
> ```bash
>code example!
>```

Happy Labbing! 🥳🧪

