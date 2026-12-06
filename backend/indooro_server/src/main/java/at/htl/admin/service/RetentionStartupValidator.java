package at.htl.admin.service;

import io.quarkus.runtime.StartupEvent;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.event.Observes;
import jakarta.inject.Inject;

/** Bricht den Start ab, wenn ein Aufbewahrungswert ungueltig ist (z. B. 0 Tage wuerde alles loeschen). */
@ApplicationScoped
public class RetentionStartupValidator {

    @Inject
    RetentionPolicy policy;

    void onStart(@Observes StartupEvent event) {
        policy.validate();
    }
}
