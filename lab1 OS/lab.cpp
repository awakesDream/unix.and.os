#include <iostream>
#include <pthread.h>
#include <string>
#include <unistd.h>
#include <cstdlib>

using namespace std;

class Event {
public:
    int number;
    string message;

    Event(int n) {
        number = n;
        message = "Event data " + to_string(n);
    }
};

class EventMonitor {
private:
    pthread_mutex_t lock;
    pthread_cond_t cond;

    Event* currentEvent;
    bool eventReady;
    bool finished;

public:
    EventMonitor() {
        pthread_mutex_init(&lock, NULL);
        pthread_cond_init(&cond, NULL);

        currentEvent = nullptr;
        eventReady = false;
        finished = false;
    }

    ~EventMonitor() {
        delete currentEvent;

        pthread_cond_destroy(&cond);
        pthread_mutex_destroy(&lock);
    }

    void sendEvent(Event* newEvent) {
        pthread_mutex_lock(&lock);

        while (eventReady && !finished) {
            pthread_cond_wait(&cond, &lock);
        }

        if (finished) {
            pthread_mutex_unlock(&lock);
            delete newEvent;
            return;
        }

        currentEvent = newEvent;
        eventReady = true;

        cout << "Поставщик: отправлено событие №"
             << newEvent->number << endl;

        pthread_cond_signal(&cond);
        pthread_mutex_unlock(&lock);
    }

    Event* getEvent() {
        pthread_mutex_lock(&lock);

        while (!eventReady && !finished) {
            pthread_cond_wait(&cond, &lock);
        }

        if (!eventReady) {
            pthread_mutex_unlock(&lock);
            return nullptr;
        }

        Event* received = currentEvent;

        currentEvent = nullptr;
        eventReady = false;

        cout << "Потребитель: получено событие №"
             << received->number << " ("
             << received->message << ")" << endl << endl;

        pthread_cond_signal(&cond);
        pthread_mutex_unlock(&lock);

        return received;
    }

    void finish() {
        pthread_mutex_lock(&lock);

        finished = true;
        pthread_cond_broadcast(&cond);

        pthread_mutex_unlock(&lock);
    }
};

struct Parameters {
    EventMonitor* monitor;
    int count;
};

void* sender(void* arg) {
    Parameters* p = static_cast<Parameters*>(arg);

    for (int i = 1; i <= p->count; i++) {
        sleep(1);

        Event* e = new Event(i);
        p->monitor->sendEvent(e);
    }

    return nullptr;
}

void* receiver(void* arg) {
    Parameters* p = static_cast<Parameters*>(arg);

    while (true) {
        Event* e = p->monitor->getEvent();

        if (e == nullptr) {
            break;
        }

        delete e;
    }

    return nullptr;
}

int main(int argc, char* argv[]) {
    int count = 5;

    if (argc > 2) {
        cerr << "Использование: ./monitor [число событий]" << endl;
        return 1;
    }

    if (argc == 2) {
        count = atoi(argv[1]);
    }

    if (count < 1 || count > 1000) {
        cerr << "Допустимое количество событий: от 1 до 1000"
             << endl;
        return 1;
    }

    EventMonitor monitor;
    Parameters params{&monitor, count};

    pthread_t senderThread;
    pthread_t receiverThread;

    if (pthread_create(&receiverThread, nullptr, receiver, &params) != 0) {
        cerr << "Не удалось создать поток-потребитель" << endl;
        return 1;
    }

    if (pthread_create(&senderThread, nullptr, sender, &params) != 0) {
        monitor.finish();
        pthread_join(receiverThread, nullptr);

        cerr << "Не удалось создать поток-поставщик" << endl;
        return 1;
    }

    pthread_join(senderThread, nullptr);

    monitor.finish();

    pthread_join(receiverThread, nullptr);

    cout << "Все события обработаны. Программа завершена." << endl;

    return 0;
}
